import CoreAudio
import Foundation

enum DeviceCategory: String, Codable, CaseIterable {
    case airpods
    case bluetoothHeadset
    case bluetoothSpeaker
    case bluetoothDevice
    case usbMic
    case jack35
    case builtInMic
    case continuity
    case virtual
    case other

    var displayName: String {
        switch self {
        case .airpods: return "AirPods"
        case .bluetoothHeadset: return "蓝牙耳机"
        case .bluetoothSpeaker: return "蓝牙音箱"
        case .bluetoothDevice: return "蓝牙设备"
        case .usbMic: return "Type-C / USB 话筒"
        case .jack35: return "3.5mm 外接"
        case .builtInMic: return "内建麦克风"
        case .continuity: return "连续互通"
        case .virtual: return "虚拟设备"
        case .other: return "其他输入"
        }
    }

    var sortOrder: Int {
        switch self {
        case .usbMic: return 0
        case .jack35: return 1
        case .airpods: return 2
        case .bluetoothHeadset: return 3
        case .bluetoothSpeaker: return 4
        case .bluetoothDevice: return 5
        case .builtInMic: return 6
        case .continuity: return 7
        case .virtual: return 8
        case .other: return 9
        }
    }

    var isBluetooth: Bool {
        self == .airpods || self == .bluetoothHeadset || self == .bluetoothSpeaker || self == .bluetoothDevice
    }

    var assetName: String {
        switch self {
        case .airpods: return "DeviceAirPods"
        case .bluetoothHeadset: return "DeviceBluetooth"
        case .bluetoothSpeaker: return "DeviceBluetoothSpeaker"
        case .bluetoothDevice: return "DeviceBluetoothAudio"
        case .usbMic: return "DeviceUSBC"
        case .jack35: return "DeviceJack35"
        case .builtInMic: return "DeviceMacBook"
        case .continuity: return "DeviceIPhone"
        case .virtual: return "DeviceMic"
        case .other: return "DeviceMic"
        }
    }

    var menuBarAssetName: String {
        switch self {
        case .airpods: return "MenuAirPods"
        case .bluetoothHeadset: return "MenuBluetooth"
        case .bluetoothSpeaker: return "MenuBluetoothSpeaker"
        case .bluetoothDevice: return "MenuBluetooth"
        case .usbMic: return "MenuUSBC"
        case .jack35: return "MenuJack35"
        case .builtInMic: return "MenuMacBook"
        case .continuity: return "MenuIPhone"
        case .virtual, .other: return "MenuMic"
        }
    }

    var defaultPriorityRank: Int {
        switch self {
        case .usbMic: return 10
        case .jack35: return 20
        case .airpods: return 30
        case .bluetoothHeadset: return 35
        case .bluetoothSpeaker: return 40
        case .bluetoothDevice: return 45
        case .builtInMic: return 50
        case .continuity: return 60
        case .other: return 70
        case .virtual: return 80
        }
    }
}

struct InputEndpoint: Identifiable, Equatable {
    /// Stable identifier across restarts: `deviceUID` or `deviceUID::fourCC` for multi-source built-in devices.
    let id: String
    let deviceID: UInt32
    let deviceUID: String
    let dataSourceID: UInt32?
    let rawName: String
    let sourceName: String?
    let manufacturer: String
    let transportType: UInt32
    let sampleRate: Double
    let inputChannels: Int
    let isJackConnected: Bool?
    let category: DeviceCategory
    let isDefault: Bool
    let isActiveSource: Bool

    var effectiveName: String {
        if let sourceName, !sourceName.isEmpty, sourceName != rawName, dataSourceID != nil {
            return sourceName
        }
        return rawName
    }

    var transportDescription: String {
        let rateStr = sampleRate > 0 ? String(format: "%.0f kHz", sampleRate / 1000.0) : nil
        let label: String
        if transportType == kAudioDeviceTransportTypeBluetoothLE {
            label = category == .airpods ? "AirPods · LE" : "\(category.displayName) · LE"
        } else if transportType == kAudioDeviceTransportTypeThunderbolt {
            label = "Thunderbolt 话筒"
        } else if transportType == kAudioDeviceTransportTypeAVB {
            label = "AVB 网络音频"
        } else {
            label = category.displayName
        }
        let parts = [label, rateStr].compactMap { $0 }
        return parts.joined(separator: " · ")
    }
}

struct ActiveAudioApp: Identifiable, Equatable {
    let pid: pid_t
    let bundleID: String
    let name: String
    let deviceIDs: [UInt32]
    let deviceNames: [String]
    let isUsingDefaultDevice: Bool
    let isFrontmost: Bool

    var id: String {
        bundleID.isEmpty ? "pid:\(pid)" : "\(bundleID):\(pid)"
    }
}

enum SwitchingMode: String, Codable, CaseIterable {
    case priority
    case perApp

    var title: String {
        switch self {
        case .priority: return "优先级"
        case .perApp: return "按 App"
        }
    }
}

struct AppMicRule: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var bundleID: String
    var appName: String
    var targetEndpointID: String
    var targetDisplayName: String
    var isEnabled: Bool = true
}

struct SwitchLogEntry: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var timestamp: Date
    var fromName: String
    var toName: String
    var reason: String
}

struct DeviceMetadata: Codable, Equatable {
    var lastKnownName: String
    var categoryRaw: String
    var customAlias: String?
    var isHidden: Bool = false

    var category: DeviceCategory {
        DeviceCategory(rawValue: categoryRaw) ?? .other
    }
}

struct AppConfig: Codable, Equatable {
    var switchingMode: SwitchingMode = .priority
    var priorityOrder: [String] = []
    var hiddenEndpointIDs: Set<String> = []
    var deviceAliases: [String: String] = [:]
    var customDeviceIcons: [String: String] = [:]
    var knownDevices: [String: DeviceMetadata] = [:]
    var appRules: [AppMicRule] = []
    var blockBluetoothAutoHijack: Bool = true
    var autoSwitchOnPlugIn: Bool = true
    var debounceMilliseconds: Int = 350
    var cooldownMilliseconds: Int = 1500
    var unlockWhenLockedDeviceDisconnects: Bool = true
    var softMutedVolumes: [String: Float] = [:]
    var switchLogs: [SwitchLogEntry] = []

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        switchingMode = try c.decodeIfPresent(SwitchingMode.self, forKey: .switchingMode) ?? .priority
        priorityOrder = try c.decodeIfPresent([String].self, forKey: .priorityOrder) ?? []
        hiddenEndpointIDs = try c.decodeIfPresent(Set<String>.self, forKey: .hiddenEndpointIDs) ?? []
        deviceAliases = try c.decodeIfPresent([String: String].self, forKey: .deviceAliases) ?? [:]
        customDeviceIcons = try c.decodeIfPresent([String: String].self, forKey: .customDeviceIcons) ?? [:]
        knownDevices = try c.decodeIfPresent([String: DeviceMetadata].self, forKey: .knownDevices) ?? [:]
        appRules = try c.decodeIfPresent([AppMicRule].self, forKey: .appRules) ?? []
        blockBluetoothAutoHijack = try c.decodeIfPresent(Bool.self, forKey: .blockBluetoothAutoHijack) ?? true
        autoSwitchOnPlugIn = try c.decodeIfPresent(Bool.self, forKey: .autoSwitchOnPlugIn) ?? true
        debounceMilliseconds = try c.decodeIfPresent(Int.self, forKey: .debounceMilliseconds) ?? 350
        cooldownMilliseconds = try c.decodeIfPresent(Int.self, forKey: .cooldownMilliseconds) ?? 1500
        unlockWhenLockedDeviceDisconnects = try c.decodeIfPresent(Bool.self, forKey: .unlockWhenLockedDeviceDisconnects) ?? true
        softMutedVolumes = try c.decodeIfPresent([String: Float].self, forKey: .softMutedVolumes) ?? [:]
        switchLogs = try c.decodeIfPresent([SwitchLogEntry].self, forKey: .switchLogs) ?? []
    }
}

struct DeviceControlState: Equatable {
    var volume: Float = 1.0
    var isVolumeSettable: Bool = false
    var isMuted: Bool = false
    var isHardwareMuteSupported: Bool = false
    var isSoftMuted: Bool = false
    var canMute: Bool = false
}

enum MicPermissionState: Equatable {
    case notDetermined
    case authorized
    case denied
}
