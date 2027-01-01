import AppKit
import CoreAudio
import Foundation

struct AudioSnapshot: Equatable {
    var endpoints: [InputEndpoint] = []
    var activeApps: [ActiveAudioApp] = []
    var defaultDeviceID: AudioDeviceID = kAudioObjectUnknown
    var defaultEndpointID: String?
    var controlState: DeviceControlState = DeviceControlState()

    var defaultEndpoint: InputEndpoint? {
        guard let id = defaultEndpointID else { return nil }
        return endpoints.first { $0.id == id }
    }
}

enum FourCC {
    static func string(from code: UInt32) -> String {
        let bytes: [UInt8] = [
            UInt8((code >> 24) & 0xFF),
            UInt8((code >> 16) & 0xFF),
            UInt8((code >> 8) & 0xFF),
            UInt8(code & 0xFF)
        ]
        return String(bytes: bytes, encoding: .macOSRoman)?.trimmingCharacters(in: .whitespaces) ?? String(code)
    }
}

final class AudioMonitor {
    private(set) var snapshot = AudioSnapshot()
    var onSnapshotUpdate: ((AudioSnapshot, AudioSnapshot) -> Void)?

    private let listenerQueue = DispatchQueue(label: "local.micdock.coreaudio.listener", qos: .userInteractive)
    private var observedDeviceIDs: Set<AudioObjectID> = []
    private var observedProcessIDs: Set<AudioObjectID> = []
    private var isStarted = false
    private var refreshScheduled = false
    private var workspaceObserver: NSObjectProtocol?
    private let ownPID = ProcessInfo.processInfo.processIdentifier

    private let systemObject = AudioObjectID(kAudioObjectSystemObject)

    private var systemAddresses: [AudioObjectPropertyAddress] = [
        AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        ),
        AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        ),
        AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyProcessObjectList,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
    ]

    private var deviceAddresses: [AudioObjectPropertyAddress] = [
        AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDataSource,
            mScope: kAudioDevicePropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        ),
        AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDataSources,
            mScope: kAudioDevicePropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        ),
        AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyJackIsConnected,
            mScope: kAudioDevicePropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        ),
        AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        ),
        AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioDevicePropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        ),
        AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioDevicePropertyScopeInput,
            mElement: 1
        ),
        AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyNominalSampleRate,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
    ]

    private var processAddresses: [AudioObjectPropertyAddress] = [
        AudioObjectPropertyAddress(
            mSelector: kAudioProcessPropertyIsRunningInput,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        ),
        AudioObjectPropertyAddress(
            mSelector: kAudioProcessPropertyDevices,
            mScope: kAudioDevicePropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
    ]

    private lazy var systemListenerBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
        self?.scheduleRefresh()
    }

    private lazy var deviceListenerBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
        self?.scheduleRefresh()
    }

    private lazy var processListenerBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
        self?.scheduleRefresh()
    }

    func start() {
        guard !isStarted else { return }
        isStarted = true

        for var addr in systemAddresses {
            AudioObjectAddPropertyListenerBlock(systemObject, &addr, listenerQueue, systemListenerBlock)
        }

        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.scheduleRefresh()
        }

        refreshNow()
    }

    func stop() {
        guard isStarted else { return }
        isStarted = false

        for var addr in systemAddresses {
            AudioObjectRemovePropertyListenerBlock(systemObject, &addr, listenerQueue, systemListenerBlock)
        }
        detachAllDeviceListeners()
        detachAllProcessListeners()

        if let workspaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(workspaceObserver)
            self.workspaceObserver = nil
        }
    }

    deinit {
        stop()
    }

    func refreshNow() {
        let newSnapshot = collectSnapshot()
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let old = self.snapshot
            self.snapshot = newSnapshot
            ConfigStore.shared.registerSeenEndpoints(newSnapshot.endpoints)
            if old != newSnapshot {
                self.onSnapshotUpdate?(old, newSnapshot)
                NotificationCenter.default.post(name: .audioSnapshotDidChange, object: self)
            }
        }
    }

    private func scheduleRefresh() {
        listenerQueue.async { [weak self] in
            guard let self, !self.refreshScheduled else { return }
            self.refreshScheduled = true
            self.listenerQueue.asyncAfter(deadline: .now() + .milliseconds(50)) { [weak self] in
                guard let self else { return }
                self.refreshScheduled = false
                self.refreshNow()
            }
        }
    }

    private func collectSnapshot() -> AudioSnapshot {
        let allDeviceIDs = Self.getAudioObjectIDArray(objectID: systemObject, selector: kAudioHardwarePropertyDevices)
        let defaultID = Self.getDefaultInputDeviceID()

        updateDeviceListeners(Set(allDeviceIDs))

        var endpoints: [InputEndpoint] = []
        var deviceNameMap: [AudioDeviceID: String] = [:]

        for deviceID in allDeviceIDs {
            let inputChannels = Self.getInputChannelCount(deviceID: deviceID)
            guard inputChannels > 0 else { continue }

            let deviceUID = Self.getStringProperty(objectID: deviceID, selector: kAudioDevicePropertyDeviceUID) ?? "device:\(deviceID)"
            let rawName = Self.getStringProperty(objectID: deviceID, selector: kAudioObjectPropertyName) ?? "未知话筒"
            let manufacturer = Self.getStringProperty(objectID: deviceID, selector: kAudioObjectPropertyManufacturer) ?? ""
            let transport = Self.getUInt32Property(objectID: deviceID, selector: kAudioDevicePropertyTransportType) ?? 0
            let sampleRate = Self.getDoubleProperty(objectID: deviceID, selector: kAudioDevicePropertyNominalSampleRate) ?? 0
            let jackConnected = Self.getOptionalBoolProperty(objectID: deviceID, selector: kAudioDevicePropertyJackIsConnected, scope: kAudioDevicePropertyScopeInput)
            let dataSources = Self.getDataSources(deviceID: deviceID, scope: kAudioDevicePropertyScopeInput)
            let currentDataSource = Self.getUInt32Property(objectID: deviceID, selector: kAudioDevicePropertyDataSource, scope: kAudioDevicePropertyScopeInput)

            deviceNameMap[deviceID] = rawName

            if dataSources.count > 1 {
                for srcID in dataSources {
                    let srcName = Self.getDataSourceName(deviceID: deviceID, dataSourceID: srcID, scope: kAudioDevicePropertyScopeInput) ?? FourCC.string(from: srcID)
                    let isSelectedSource = (currentDataSource == srcID)
                    let isDefaultEndpoint = (deviceID == defaultID) && isSelectedSource
                    let category = Self.classify(
                        transport: transport,
                        rawName: rawName,
                        sourceName: srcName,
                        manufacturer: manufacturer,
                        dataSourceID: srcID,
                        jackConnected: jackConnected
                    )
                    // Avoid exposing a disconnected external 3.5mm jack source unless currently selected
                    if category == .jack35 && jackConnected == false && !isDefaultEndpoint {
                        continue
                    }
                    let epID = "\(deviceUID)::\(FourCC.string(from: srcID))"
                    endpoints.append(InputEndpoint(
                        id: epID,
                        deviceID: deviceID,
                        deviceUID: deviceUID,
                        dataSourceID: srcID,
                        rawName: rawName,
                        sourceName: srcName,
                        manufacturer: manufacturer,
                        transportType: transport,
                        sampleRate: sampleRate,
                        inputChannels: inputChannels,
                        isJackConnected: jackConnected,
                        category: category,
                        isDefault: isDefaultEndpoint,
                        isActiveSource: isSelectedSource
                    ))
                }
            } else {
                let singleSourceID = currentDataSource ?? dataSources.first
                let singleSourceName = singleSourceID.flatMap {
                    Self.getDataSourceName(deviceID: deviceID, dataSourceID: $0, scope: kAudioDevicePropertyScopeInput)
                }
                let category = Self.classify(
                    transport: transport,
                    rawName: rawName,
                    sourceName: singleSourceName,
                    manufacturer: manufacturer,
                    dataSourceID: singleSourceID,
                    jackConnected: jackConnected
                )
                endpoints.append(InputEndpoint(
                    id: deviceUID,
                    deviceID: deviceID,
                    deviceUID: deviceUID,
                    dataSourceID: singleSourceID,
                    rawName: rawName,
                    sourceName: singleSourceName,
                    manufacturer: manufacturer,
                    transportType: transport,
                    sampleRate: sampleRate,
                    inputChannels: inputChannels,
                    isJackConnected: jackConnected,
                    category: category,
                    isDefault: deviceID == defaultID,
                    isActiveSource: true
                ))
            }
        }

        let defaultEndpoint = endpoints.first(where: { $0.isDefault }) ?? endpoints.first(where: { $0.deviceID == defaultID })
        let processIDs = Self.getAudioObjectIDArray(objectID: systemObject, selector: kAudioHardwarePropertyProcessObjectList)
        updateProcessListeners(Set(processIDs))

        let activeApps = collectActiveApps(processIDs: processIDs, defaultDeviceID: defaultID, deviceNameMap: deviceNameMap)
        let controlState = defaultEndpoint.map { AudioDeviceController.readControlState(for: $0) } ?? DeviceControlState()

        endpoints.sort { lhs, rhs in
            if lhs.category.sortOrder != rhs.category.sortOrder {
                return lhs.category.sortOrder < rhs.category.sortOrder
            }
            return lhs.effectiveName.localizedCaseInsensitiveCompare(rhs.effectiveName) == .orderedAscending
        }

        return AudioSnapshot(
            endpoints: endpoints,
            activeApps: activeApps,
            defaultDeviceID: defaultID,
            defaultEndpointID: defaultEndpoint?.id,
            controlState: controlState
        )
    }

    private func collectActiveApps(
        processIDs: [AudioObjectID],
        defaultDeviceID: AudioDeviceID,
        deviceNameMap: [AudioDeviceID: String]
    ) -> [ActiveAudioApp] {
        let frontmostBundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        let frontmostPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        var result: [ActiveAudioApp] = []

        for procObj in processIDs {
            guard let isRunningInput = Self.getUInt32Property(objectID: procObj, selector: kAudioProcessPropertyIsRunningInput),
                  isRunningInput != 0 else {
                continue
            }
            let pid = Self.getPIDProperty(objectID: procObj)
            guard pid > 0, pid != ownPID else { continue }

            let bundleID = Self.getStringProperty(objectID: procObj, selector: kAudioProcessPropertyBundleID) ?? ""
            let runningApp = NSRunningApplication(processIdentifier: pid)
            let appName: String
            if let localized = runningApp?.localizedName, !localized.isEmpty {
                appName = localized
            } else if !bundleID.isEmpty {
                appName = bundleID.split(separator: ".").last.map(String.init) ?? bundleID
            } else {
                appName = "进程 #\(pid)"
            }

            let usedDeviceIDs = Self.getAudioObjectIDArray(
                objectID: procObj,
                selector: kAudioProcessPropertyDevices,
                scope: kAudioDevicePropertyScopeInput
            )
            let usedDeviceNames = usedDeviceIDs.map { id in
                deviceNameMap[id] ?? Self.getStringProperty(objectID: id, selector: kAudioObjectPropertyName) ?? "未知设备"
            }
            let usesDefault = usedDeviceIDs.isEmpty || usedDeviceIDs.contains(defaultDeviceID)
            let isFrontmost = (pid == frontmostPID) || (!bundleID.isEmpty && bundleID == frontmostBundleID)

            result.append(ActiveAudioApp(
                pid: pid,
                bundleID: bundleID,
                name: appName,
                deviceIDs: usedDeviceIDs,
                deviceNames: usedDeviceNames,
                isUsingDefaultDevice: usesDefault,
                isFrontmost: isFrontmost
            ))
        }

        result.sort { lhs, rhs in
            if lhs.isFrontmost != rhs.isFrontmost { return lhs.isFrontmost }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
        return result
    }

    private func updateDeviceListeners(_ newSet: Set<AudioObjectID>) {
        let toRemove = observedDeviceIDs.subtracting(newSet)
        let toAdd = newSet.subtracting(observedDeviceIDs)

        for id in toRemove {
            for var addr in deviceAddresses {
                AudioObjectRemovePropertyListenerBlock(id, &addr, listenerQueue, deviceListenerBlock)
            }
        }
        for id in toAdd {
            for var addr in deviceAddresses {
                AudioObjectAddPropertyListenerBlock(id, &addr, listenerQueue, deviceListenerBlock)
            }
        }
        observedDeviceIDs = newSet
    }

    private func updateProcessListeners(_ newSet: Set<AudioObjectID>) {
        let toRemove = observedProcessIDs.subtracting(newSet)
        let toAdd = newSet.subtracting(observedProcessIDs)

        for id in toRemove {
            for var addr in processAddresses {
                AudioObjectRemovePropertyListenerBlock(id, &addr, listenerQueue, processListenerBlock)
            }
        }
        for id in toAdd {
            for var addr in processAddresses {
                AudioObjectAddPropertyListenerBlock(id, &addr, listenerQueue, processListenerBlock)
            }
        }
        observedProcessIDs = newSet
    }

    private func detachAllDeviceListeners() {
        for id in observedDeviceIDs {
            for var addr in deviceAddresses {
                AudioObjectRemovePropertyListenerBlock(id, &addr, listenerQueue, deviceListenerBlock)
            }
        }
        observedDeviceIDs.removeAll()
    }

    private func detachAllProcessListeners() {
        for id in observedProcessIDs {
            for var addr in processAddresses {
                AudioObjectRemovePropertyListenerBlock(id, &addr, listenerQueue, processListenerBlock)
            }
        }
        observedProcessIDs.removeAll()
    }

    // MARK: - Classification

    private static func classify(
        transport: UInt32,
        rawName: String,
        sourceName: String?,
        manufacturer: String,
        dataSourceID: UInt32?,
        jackConnected: Bool?
    ) -> DeviceCategory {
        let combined = [rawName, sourceName ?? "", manufacturer].joined(separator: " ").lowercased()

        if transport == kAudioDeviceTransportTypeContinuityCaptureWired ||
            transport == kAudioDeviceTransportTypeContinuityCaptureWireless {
            return .continuity
        }

        if transport == kAudioDeviceTransportTypeBluetooth ||
            transport == kAudioDeviceTransportTypeBluetoothLE {
            return BluetoothAudioManager.classifyBluetooth(name: combined)
        }

        if transport == kAudioDeviceTransportTypeUSB ||
            transport == kAudioDeviceTransportTypeThunderbolt ||
            transport == kAudioDeviceTransportTypeFireWire ||
            transport == kAudioDeviceTransportTypeAVB ||
            transport == kAudioDeviceTransportTypePCI {
            return .usbMic
        }

        if transport == kAudioDeviceTransportTypeVirtual ||
            transport == kAudioDeviceTransportTypeAggregate ||
            combined.contains("blackhole") ||
            combined.contains("loopback") ||
            combined.contains("virtual") ||
            combined.contains("teams audio") {
            return .virtual
        }

        if transport == kAudioDeviceTransportTypeBuiltIn {
            let sourceFourCC = dataSourceID.map { FourCC.string(from: $0).lowercased() } ?? ""
            let looksExternal = sourceFourCC == "emic" ||
                sourceFourCC == "line" ||
                combined.contains("external") ||
                combined.contains("外接") ||
                combined.contains("headset") ||
                combined.contains("耳麦") ||
                combined.contains("line in") ||
                combined.contains("线路输入")
            if looksExternal || (jackConnected == true && !sourceFourCC.contains("imic") && !combined.contains("macbook")) {
                return .jack35
            }
            return .builtInMic
        }

        if combined.contains("airpods") { return .airpods }
        if combined.contains("iphone") || combined.contains("ipad") { return .continuity }
        if combined.contains("usb") || combined.contains("type-c") || combined.contains("microphone") { return .usbMic }
        return .other
    }

    // MARK: - CoreAudio Property Helpers

    static func getDefaultInputDeviceID() -> AudioDeviceID {
        var deviceID = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &deviceID)
        return status == noErr ? deviceID : AudioDeviceID(kAudioObjectUnknown)
    }

    static func getAudioObjectIDArray(
        objectID: AudioObjectID,
        selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> [AudioObjectID] {
        var addr = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(objectID, &addr) else { return [] }
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(objectID, &addr, 0, nil, &size) == noErr, size > 0 else { return [] }
        let count = Int(size) / MemoryLayout<AudioObjectID>.size
        var items = Array(repeating: AudioObjectID(0), count: count)
        guard AudioObjectGetPropertyData(objectID, &addr, 0, nil, &size, &items) == noErr else { return [] }
        return items
    }

    static func getStringProperty(
        objectID: AudioObjectID,
        selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> String? {
        var addr = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(objectID, &addr) else { return nil }
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(objectID, &addr, 0, nil, &size, &value) == noErr,
              let cfStr = value?.takeRetainedValue() else {
            return nil
        }
        return cfStr as String
    }

    static func getUInt32Property(
        objectID: AudioObjectID,
        selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
        element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain
    ) -> UInt32? {
        var addr = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element)
        guard AudioObjectHasProperty(objectID, &addr) else { return nil }
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(objectID, &addr, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }

    static func getOptionalBoolProperty(
        objectID: AudioObjectID,
        selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> Bool? {
        guard let v = getUInt32Property(objectID: objectID, selector: selector, scope: scope) else { return nil }
        return v != 0
    }

    static func getDoubleProperty(
        objectID: AudioObjectID,
        selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> Double? {
        var addr = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectHasProperty(objectID, &addr) else { return nil }
        var value: Double = 0
        var size = UInt32(MemoryLayout<Double>.size)
        guard AudioObjectGetPropertyData(objectID, &addr, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }

    static func getPIDProperty(objectID: AudioObjectID) -> pid_t {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioProcessPropertyPID,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(objectID, &addr) else { return 0 }
        var pid: pid_t = 0
        var size = UInt32(MemoryLayout<pid_t>.size)
        guard AudioObjectGetPropertyData(objectID, &addr, 0, nil, &size, &pid) == noErr else { return 0 }
        return pid
    }

    static func getInputChannelCount(deviceID: AudioDeviceID) -> Int {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamConfiguration,
            mScope: kAudioDevicePropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(deviceID, &addr) else { return 0 }
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(deviceID, &addr, 0, nil, &size) == noErr, size > 0 else { return 0 }
        let raw = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { raw.deallocate() }
        guard AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, raw) == noErr else { return 0 }
        let bufferList = raw.assumingMemoryBound(to: AudioBufferList.self)
        let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
        return buffers.reduce(0) { $0 + Int($1.mNumberChannels) }
    }

    static func getDataSources(deviceID: AudioDeviceID, scope: AudioObjectPropertyScope) -> [UInt32] {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDataSources,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(deviceID, &addr) else { return [] }
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(deviceID, &addr, 0, nil, &size) == noErr, size > 0 else { return [] }
        let count = Int(size) / MemoryLayout<UInt32>.size
        var sources = Array(repeating: UInt32(0), count: count)
        guard AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, &sources) == noErr else { return [] }
        return sources
    }

    static func getDataSourceName(deviceID: AudioDeviceID, dataSourceID: UInt32, scope: AudioObjectPropertyScope) -> String? {
        var srcID = dataSourceID
        var cfName: Unmanaged<CFString>?
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDataSourceNameForIDCFString,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(deviceID, &addr) else { return nil }

        let status = withUnsafeMutablePointer(to: &srcID) { srcPtr in
            withUnsafeMutablePointer(to: &cfName) { namePtr in
                var translation = AudioValueTranslation(
                    mInputData: srcPtr,
                    mInputDataSize: UInt32(MemoryLayout<UInt32>.size),
                    mOutputData: namePtr,
                    mOutputDataSize: UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
                )
                var size = UInt32(MemoryLayout<AudioValueTranslation>.size)
                return AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, &translation)
            }
        }
        guard status == noErr, let retained = cfName?.takeRetainedValue() else {
            return nil
        }
        return retained as String
    }
}
