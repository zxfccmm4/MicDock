import AppKit

final class StatusBarController: NSObject, NSPopoverDelegate {
    private let statusItem: NSStatusItem
    private let popover: NSPopover
    private let popoverVC: PopoverViewController
    private let monitor: AudioMonitor
    private let engine: SwitchingEngine
    private let meter: InputLevelMeter
    private let onOpenSettings: (String?) -> Void

    init(
        monitor: AudioMonitor,
        engine: SwitchingEngine,
        meter: InputLevelMeter,
        onOpenSettings: @escaping (String?) -> Void
    ) {
        self.monitor = monitor
        self.engine = engine
        self.meter = meter
        self.onOpenSettings = onOpenSettings

        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.popover = NSPopover()
        self.popoverVC = PopoverViewController(
            monitor: monitor,
            engine: engine,
            meter: meter,
            onOpenSettings: onOpenSettings
        )
        super.init()

        popover.contentViewController = popoverVC
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self

        if let button = statusItem.button {
            button.target = self
            button.action = #selector(handleStatusButtonClick(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.imagePosition = .imageLeading
        }

        NotificationCenter.default.addObserver(self, selector: #selector(refreshStatusIcon), name: .audioSnapshotDidChange, object: monitor)
        NotificationCenter.default.addObserver(self, selector: #selector(refreshStatusIcon), name: .switchStateDidChange, object: engine)
        NotificationCenter.default.addObserver(self, selector: #selector(refreshStatusIcon), name: .configDidChange, object: ConfigStore.shared)

        refreshStatusIcon()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func handleStatusButtonClick(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else {
            togglePopover(sender)
            return
        }
        if event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            showContextMenu(from: sender)
        } else {
            togglePopover(sender)
        }
    }

    private func togglePopover(_ sender: NSStatusBarButton) {
        if popover.isShown {
            popover.performClose(sender)
        } else {
            popoverVC.refresh()
            popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    func closePopover() {
        if popover.isShown {
            popover.performClose(nil)
        }
    }

    @objc private func refreshStatusIcon() {
        guard let button = statusItem.button else { return }
        let snapshot = monitor.snapshot
        let defaultEp = snapshot.defaultEndpoint
        let isMuted = snapshot.controlState.isMuted
        let hasActiveApps = !snapshot.activeApps.isEmpty

        let imageName: String
        if isMuted {
            imageName = "MenuMicMuted"
        } else if let defaultEp {
            imageName = DeviceIconResolver.menuAssetName(for: defaultEp)
        } else {
            imageName = "MenuMic"
        }

        let img = NSImage(named: imageName)
        img?.isTemplate = true
        img?.size = NSSize(width: 17, height: 17)
        button.image = img

        // Show subtle active-mic dot indicator in title when an app is recording
        if isMuted {
            button.title = ""
            button.appearsDisabled = false
        } else if hasActiveApps {
            let dot = NSAttributedString(
                string: "●",
                attributes: [
                    .font: NSFont.systemFont(ofSize: 7, weight: .bold),
                    .foregroundColor: NSColor.systemOrange,
                    .baselineOffset: 2.0
                ]
            )
            button.attributedTitle = dot
        } else {
            button.title = ""
        }

        let deviceLabel = defaultEp.map { ConfigStore.shared.displayName(for: $0) } ?? "无输入设备"
        let statusParts = [
            "MicDock · \(deviceLabel)",
            isMuted ? "已静音" : nil,
            engine.manualLockEndpointID != nil ? "已锁定" : nil,
            hasActiveApps ? "\(snapshot.activeApps.count) 个应用正在使用话筒" : nil
        ].compactMap { $0 }
        button.toolTip = statusParts.joined(separator: "\n")
    }

    // MARK: - NSPopoverDelegate

    func popoverWillShow(_ notification: Notification) {
        popoverVC.popoverWillBecomeVisible()
    }

    func popoverDidClose(_ notification: Notification) {
        popoverVC.popoverDidHide()
    }

    // MARK: - Quick Right-Click Menu

    private func showContextMenu(from button: NSStatusBarButton) {
        let menu = NSMenu()
        let snapshot = monitor.snapshot
        let cfg = ConfigStore.shared.config

        if let current = snapshot.defaultEndpoint {
            let muteItem = NSMenuItem(
                title: snapshot.controlState.isMuted ? "取消静音" : "静音话筒",
                action: #selector(toggleMuteAction),
                keyEquivalent: ""
            )
            muteItem.target = self
            menu.addItem(muteItem)

            let lockTitle = engine.manualLockEndpointID == nil
                ? "锁定当前话筒（\(ConfigStore.shared.displayName(for: current))）"
                : "解除手动锁定"
            let lockItem = NSMenuItem(title: lockTitle, action: #selector(toggleLockAction), keyEquivalent: "")
            lockItem.target = self
            menu.addItem(lockItem)
            menu.addItem(.separator())
        }

        let visibleEndpoints = snapshot.endpoints.filter { !cfg.hiddenEndpointIDs.contains($0.id) }
        for ep in visibleEndpoints {
            let item = NSMenuItem(
                title: ConfigStore.shared.displayName(for: ep),
                action: #selector(switchEndpointAction(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = ep.id
            item.state = ep.isDefault ? .on : .off
            item.image = NSImage(named: DeviceIconResolver.menuAssetName(for: ep))
            item.image?.size = NSSize(width: 15, height: 15)
            menu.addItem(item)
        }

        menu.addItem(.separator())
        let settingsItem = NSMenuItem(title: "打开设置…", action: #selector(openSettingsAction), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let aboutItem = NSMenuItem(title: "关于 MicDock…", action: #selector(openAboutAction), keyEquivalent: "")
        aboutItem.target = self
        menu.addItem(aboutItem)

        let quitItem = NSMenuItem(title: "退出 MicDock", action: #selector(quitAction), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
        button.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func toggleMuteAction() {
        guard let current = monitor.snapshot.defaultEndpoint else { return }
        AudioDeviceController.toggleMute(for: current)
        monitor.refreshNow()
    }

    @objc private func toggleLockAction() {
        if engine.manualLockEndpointID != nil {
            engine.unlock()
        } else if let current = monitor.snapshot.defaultEndpoint {
            engine.selectManually(endpoint: current, lock: true)
        }
    }

    @objc private func switchEndpointAction(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String,
              let ep = monitor.snapshot.endpoints.first(where: { $0.id == id }) else {
            return
        }
        engine.selectManually(endpoint: ep, lock: false)
    }

    @objc private func openSettingsAction() {
        onOpenSettings(nil)
    }

    @objc private func openAboutAction() {
        onOpenSettings("about")
    }

    @objc private func quitAction() {
        NSApp.terminate(nil)
    }
}
