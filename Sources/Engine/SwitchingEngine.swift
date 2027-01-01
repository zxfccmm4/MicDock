import Foundation

final class SwitchingEngine {
    private let configStore: ConfigStore
    private let monitor: AudioMonitor

    private(set) var manualLockEndpointID: String?
    private(set) var lastStatusSummary: String = "自动管理中"

    private var pendingEvaluation: DispatchWorkItem?
    private var lastAutoSwitchTime: Date = .distantPast
    private var lastProgrammaticTargetID: String?
    private var programmaticDeadline: Date = .distantPast
    private var previousOnlineIDs: Set<String> = []
    private var isStarted = false

    init(configStore: ConfigStore = .shared, monitor: AudioMonitor) {
        self.configStore = configStore
        self.monitor = monitor
    }

    func start() {
        guard !isStarted else { return }
        isStarted = true
        previousOnlineIDs = Set(monitor.snapshot.endpoints.map(\.id))

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleConfigChange),
            name: .configDidChange,
            object: configStore
        )

        scheduleEvaluation(reason: "启动校验")
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        pendingEvaluation?.cancel()
    }

    func handleSnapshotUpdate(old: AudioSnapshot, new: AudioSnapshot) {
        let newIDs = Set(new.endpoints.map(\.id))
        let added = newIDs.subtracting(previousOnlineIDs)
        let removed = previousOnlineIDs.subtracting(newIDs)
        previousOnlineIDs = newIDs

        if let locked = manualLockEndpointID, !newIDs.contains(locked), configStore.config.unlockWhenLockedDeviceDisconnects {
            manualLockEndpointID = nil
            emitStateChange(summary: "锁定设备已断开，恢复自动")
        }

        // Ignore echo caused by our own recent programmatic switch
        if let expected = lastProgrammaticTargetID, Date() < programmaticDeadline, new.defaultEndpointID == expected {
            return
        }

        if !added.isEmpty {
            let names = added.compactMap { id in new.endpoints.first(where: { $0.id == id }) }.map { configStore.displayName(for: $0) }
            scheduleEvaluation(reason: "新设备接入：\(names.joined(separator: "、"))")
        } else if !removed.isEmpty {
            scheduleEvaluation(reason: "设备断开回退")
        } else if old.defaultEndpointID != new.defaultEndpointID {
            scheduleEvaluation(reason: "检测到系统输入变化")
        } else if old.activeApps != new.activeApps {
            scheduleEvaluation(reason: "活跃用麦应用变化")
        }
    }

    @objc private func handleConfigChange() {
        scheduleEvaluation(reason: "规则或模式已更新")
    }

    func selectManually(endpoint: InputEndpoint, lock: Bool) {
        pendingEvaluation?.cancel()
        if lock {
            manualLockEndpointID = endpoint.id
        } else {
            manualLockEndpointID = nil
        }
        let oldName = monitor.snapshot.defaultEndpoint.map { configStore.displayName(for: $0) } ?? "无"
        let newName = configStore.displayName(for: endpoint)
        performSwitch(to: endpoint, fromName: oldName, toName: newName, reason: lock ? "手动选择并锁定" : "手动选择", isManual: true)
        emitStateChange(summary: lock ? "已手动锁定：\(newName)" : "已切换：\(newName)")
    }

    func unlock() {
        guard manualLockEndpointID != nil else { return }
        manualLockEndpointID = nil
        emitStateChange(summary: "已解除锁定，恢复自动")
        scheduleEvaluation(reason: "解除手动锁定")
    }

    func setMode(_ mode: SwitchingMode) {
        configStore.update { $0.switchingMode = mode }
        emitStateChange(summary: mode == .priority ? "已切换为优先级模式" : "已切换为按 App 模式")
    }

    // MARK: - Evaluation

    private func scheduleEvaluation(reason: String) {
        pendingEvaluation?.cancel()
        let debounceMs = max(120, min(2000, configStore.config.debounceMilliseconds))
        let work = DispatchWorkItem { [weak self] in
            self?.evaluate(reason: reason)
        }
        pendingEvaluation = work
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(debounceMs), execute: work)
    }

    private func evaluate(reason: String) {
        let snapshot = monitor.snapshot
        let cfg = configStore.config

        // Respect manual lock if that device is still connected
        if let lockedID = manualLockEndpointID,
           let lockedEndpoint = snapshot.endpoints.first(where: { $0.id == lockedID }) {
            if snapshot.defaultEndpointID != lockedID {
                let oldName = snapshot.defaultEndpoint.map { configStore.displayName(for: $0) } ?? "无"
                let newName = configStore.displayName(for: lockedEndpoint)
                performSwitch(to: lockedEndpoint, fromName: oldName, toName: newName, reason: "维持手动锁定", isManual: false)
            }
            emitStateChange(summary: "已手动锁定：\(configStore.displayName(for: lockedEndpoint))")
            return
        }

        let candidates = snapshot.endpoints.filter { !cfg.hiddenEndpointIDs.contains($0.id) }
        guard !candidates.isEmpty else {
            emitStateChange(summary: "没有可用话筒")
            return
        }

        let decision: (endpoint: InputEndpoint, reason: String, summary: String)

        if cfg.switchingMode == .perApp,
           let matched = bestMatchingAppRule(snapshot: snapshot, candidates: candidates, rules: cfg.appRules) {
            decision = (
                endpoint: matched.endpoint,
                reason: "命中 App 规则：\(matched.appName)",
                summary: "按 App：\(matched.appName) → \(configStore.displayName(for: matched.endpoint))"
            )
        } else {
            let bestPriority = candidates.min {
                configStore.priorityRank(for: $0.id) < configStore.priorityRank(for: $1.id)
            }!
            let summaryName = configStore.displayName(for: bestPriority)
            if snapshot.defaultEndpointID == bestPriority.id {
                emitStateChange(summary: cfg.switchingMode == .perApp ? "按 App（未命中，回退）：\(summaryName)" : "优先级自动：\(summaryName)")
                return
            }

            // Decide if we should actually pull back when macOS changed default
            if reason == "检测到系统输入变化",
               let current = snapshot.defaultEndpoint,
               current.category.isBluetooth,
               !cfg.blockBluetoothAutoHijack {
                emitStateChange(summary: "允许蓝牙接管：\(configStore.displayName(for: current))")
                return
            }

            if reason.hasPrefix("新设备接入"),
               !cfg.autoSwitchOnPlugIn {
                return
            }

            let effectiveReason: String
            if reason == "检测到系统输入变化", let current = snapshot.defaultEndpoint, current.category.isBluetooth {
                effectiveReason = "防抢占拉回（拦截蓝牙）"
            } else if reason == "检测到系统输入变化" {
                effectiveReason = "防抢占拉回"
            } else {
                effectiveReason = reason
            }

            decision = (
                endpoint: bestPriority,
                reason: effectiveReason,
                summary: cfg.switchingMode == .perApp ? "按 App（回退）：\(summaryName)" : "优先级自动：\(summaryName)"
            )
        }

        guard snapshot.defaultEndpointID != decision.endpoint.id else {
            emitStateChange(summary: decision.summary)
            return
        }

        // Cooldown prevents rapid Bluetooth HFP handshake bounce
        let cooldownSec = Double(max(500, min(5000, cfg.cooldownMilliseconds))) / 1000.0
        if Date().timeIntervalSince(lastAutoSwitchTime) < cooldownSec && reason == "检测到系统输入变化" {
            return
        }

        let oldName = snapshot.defaultEndpoint.map { configStore.displayName(for: $0) } ?? "无"
        let newName = configStore.displayName(for: decision.endpoint)
        performSwitch(to: decision.endpoint, fromName: oldName, toName: newName, reason: decision.reason, isManual: false)
        emitStateChange(summary: decision.summary)
    }

    private func bestMatchingAppRule(
        snapshot: AudioSnapshot,
        candidates: [InputEndpoint],
        rules: [AppMicRule]
    ) -> (appName: String, endpoint: InputEndpoint)? {
        let enabledRules = rules.filter(\.isEnabled)
        guard !enabledRules.isEmpty else { return nil }

        // Prefer apps actively recording input; frontmost breaks ties
        let activeMatches = snapshot.activeApps.compactMap { app -> (order: Int, frontmost: Bool, appName: String, endpoint: InputEndpoint)? in
            guard let ruleIdx = enabledRules.firstIndex(where: { $0.bundleID == app.bundleID }),
                  let ep = candidates.first(where: { $0.id == enabledRules[ruleIdx].targetEndpointID }) else {
                return nil
            }
            return (ruleIdx, app.isFrontmost, app.name, ep)
        }

        if let winner = activeMatches.min(by: { lhs, rhs in
            if lhs.frontmost != rhs.frontmost { return lhs.frontmost }
            return lhs.order < rhs.order
        }) {
            return (winner.appName, winner.endpoint)
        }

        return nil
    }

    private func performSwitch(to endpoint: InputEndpoint, fromName: String, toName: String, reason: String, isManual: Bool) {
        if !isManual {
            lastAutoSwitchTime = Date()
        }
        lastProgrammaticTargetID = endpoint.id
        // Generic Bluetooth HFP/SCO handshakes can take longer than AirPods
        programmaticDeadline = Date().addingTimeInterval(endpoint.category.isBluetooth ? 2.8 : 1.2)

        guard AudioDeviceController.setDefaultInput(endpoint: endpoint) else {
            return
        }

        configStore.appendSwitchLog(from: fromName, to: toName, reason: reason)
        monitor.refreshNow()
    }

    private func emitStateChange(summary: String) {
        lastStatusSummary = summary
        NotificationCenter.default.post(name: .switchStateDidChange, object: self)
    }
}
