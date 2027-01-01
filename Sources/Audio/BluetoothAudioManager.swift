import Foundation
import IOBluetooth

extension Notification.Name {
    static let pairedBluetoothDidChange = Notification.Name("local.micdock.pairedBluetoothDidChange")
}

struct PairedBluetoothDevice: Identifiable, Equatable {
    let address: String
    let normalizedAddress: String
    let name: String
    let isConnected: Bool
    let category: DeviceCategory
    let isConnecting: Bool

    var id: String { address }
}

final class BluetoothAudioManager {
    static let shared = BluetoothAudioManager()

    private(set) var pairedDevices: [PairedBluetoothDevice] = []
    private var connectingAddresses: Set<String> = []
    private let workQueue = DispatchQueue(label: "local.micdock.bluetooth", qos: .utility)

    private init() {}

    func refreshPairedDevices() {
        workQueue.async { [weak self] in
            guard let self else { return }
            let devices = Self.readPairedAudioDevices(connecting: self.connectingAddresses)
            DispatchQueue.main.async {
                if self.pairedDevices != devices {
                    self.pairedDevices = devices
                    NotificationCenter.default.post(name: .pairedBluetoothDidChange, object: self)
                }
            }
        }
    }

    func offlinePairedDevices(excluding onlineEndpoints: [InputEndpoint]) -> [PairedBluetoothDevice] {
        pairedDevices.filter { bt in
            !onlineEndpoints.contains { ep in
                Self.matches(paired: bt, endpoint: ep)
            }
        }
    }

    func matchingPairedDevice(for endpoint: InputEndpoint) -> PairedBluetoothDevice? {
        guard endpoint.category.isBluetooth else { return nil }
        return pairedDevices.first { Self.matches(paired: $0, endpoint: endpoint) }
    }

    func connect(address: String, completion: ((Bool) -> Void)? = nil) {
        let normalized = Self.normalize(address)
        guard !connectingAddresses.contains(normalized) else { return }
        connectingAddresses.insert(normalized)
        refreshPairedDevices()

        workQueue.async { [weak self] in
            guard let self else { return }
            let btDevice = Self.findDevice(address: address)
            let result = btDevice?.openConnection() ?? IOReturn(kIOReturnNotFound)
            let ok = (result == kIOReturnSuccess)

            DispatchQueue.main.asyncAfter(deadline: .now() + (ok ? 1.5 : 0.3)) {
                self.connectingAddresses.remove(normalized)
                self.refreshPairedDevices()
                completion?(ok)
            }
        }
    }

    func disconnect(address: String, completion: ((Bool) -> Void)? = nil) {
        workQueue.async { [weak self] in
            guard let self else { return }
            let btDevice = Self.findDevice(address: address)
            let result = btDevice?.closeConnection() ?? IOReturn(kIOReturnNotFound)
            let ok = (result == kIOReturnSuccess)

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                self.refreshPairedDevices()
                completion?(ok)
            }
        }
    }

    func disconnectMatching(endpoint: InputEndpoint, completion: ((Bool) -> Void)? = nil) {
        guard let matched = matchingPairedDevice(for: endpoint) else {
            completion?(false)
            return
        }
        disconnect(address: matched.address, completion: completion)
    }

    // MARK: - Helpers

    private static func readPairedAudioDevices(connecting: Set<String>) -> [PairedBluetoothDevice] {
        guard let rawList = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] else {
            return []
        }

        let audioMinorClasses: Set<UInt32> = [
            UInt32(kBluetoothDeviceClassMinorAudioUnclassified),
            UInt32(kBluetoothDeviceClassMinorAudioHeadset),
            UInt32(kBluetoothDeviceClassMinorAudioHandsFree),
            UInt32(kBluetoothDeviceClassMinorAudioMicrophone),
            UInt32(kBluetoothDeviceClassMinorAudioLoudspeaker),
            UInt32(kBluetoothDeviceClassMinorAudioHeadphones),
            UInt32(kBluetoothDeviceClassMinorAudioPortable),
            UInt32(kBluetoothDeviceClassMinorAudioCar),
            UInt32(kBluetoothDeviceClassMinorAudioHiFi),
            UInt32(kBluetoothDeviceClassMinorAudioVideoConferencing)
        ]

        var items: [PairedBluetoothDevice] = []
        for dev in rawList {
            let major = dev.deviceClassMajor
            let minor = dev.deviceClassMinor
            let rawName = dev.nameOrAddress ?? ""
            let lower = rawName.lowercased()
            let address = dev.addressString ?? ""
            guard !address.isEmpty else { continue }

            let looksAudioByName = lower.contains("airpods") ||
                lower.contains("beats") ||
                lower.contains("headphone") ||
                lower.contains("headset") ||
                lower.contains("earbud") ||
                lower.contains("buds") ||
                lower.contains("speaker") ||
                lower.contains("sound") ||
                lower.contains("mic") ||
                lower.contains("xm3") || lower.contains("xm4") || lower.contains("xm5") ||
                lower.contains("bose") || lower.contains("jabra") || lower.contains("shokz") ||
                lower.contains("marshall") || lower.contains("jbl") ||
                lower.contains("耳机") || lower.contains("音箱") || lower.contains("麦克风")

            let isAudioClass = (major == UInt32(kBluetoothDeviceClassMajorAudio) && audioMinorClasses.contains(minor))
            guard isAudioClass || looksAudioByName else { continue }

            let category = classifyBluetooth(name: rawName, minorClass: minor)
            let normalized = normalize(address)
            items.append(PairedBluetoothDevice(
                address: address,
                normalizedAddress: normalized,
                name: rawName,
                isConnected: dev.isConnected(),
                category: category,
                isConnecting: connecting.contains(normalized)
            ))
        }

        items.sort { lhs, rhs in
            if lhs.isConnected != rhs.isConnected { return lhs.isConnected }
            if lhs.category.sortOrder != rhs.category.sortOrder { return lhs.category.sortOrder < rhs.category.sortOrder }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
        return items
    }

    static func classifyBluetooth(name: String, minorClass: UInt32? = nil) -> DeviceCategory {
        let lower = name.lowercased()
        if lower.contains("airpods") {
            return .airpods
        }
        if let minorClass {
            switch minorClass {
            case UInt32(kBluetoothDeviceClassMinorAudioLoudspeaker),
                 UInt32(kBluetoothDeviceClassMinorAudioPortable),
                 UInt32(kBluetoothDeviceClassMinorAudioCar),
                 UInt32(kBluetoothDeviceClassMinorAudioHiFi),
                 UInt32(kBluetoothDeviceClassMinorAudioVideoConferencing):
                return .bluetoothSpeaker
            case UInt32(kBluetoothDeviceClassMinorAudioHeadset),
                 UInt32(kBluetoothDeviceClassMinorAudioHandsFree),
                 UInt32(kBluetoothDeviceClassMinorAudioHeadphones):
                return .bluetoothHeadset
            case UInt32(kBluetoothDeviceClassMinorAudioMicrophone):
                return .bluetoothDevice
            default:
                break
            }
        }
        if lower.contains("headphone") || lower.contains("headset") || lower.contains("earbud") ||
            lower.contains("buds") || lower.contains("beats") || lower.contains("shokz") ||
            lower.contains("wh-") || lower.contains("wf-") || lower.contains("qc") ||
            lower.contains("jabra evolve") || lower.contains("耳机") || lower.contains("耳麦") {
            return .bluetoothHeadset
        }
        if lower.contains("speaker") || lower.contains("soundlink") || lower.contains("soundbar") ||
            lower.contains("jabra speak") || lower.contains("poly sync") || lower.contains("powerconf") ||
            lower.contains("marshall") || lower.contains("jbl") || lower.contains("homepod") ||
            lower.contains("音箱") || lower.contains("扬声器") || lower.contains("会议") {
            return .bluetoothSpeaker
        }
        return .bluetoothDevice
    }

    private static func findDevice(address: String) -> IOBluetoothDevice? {
        if let dev = IOBluetoothDevice(addressString: address) {
            return dev
        }
        let target = normalize(address)
        guard let list = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] else { return nil }
        return list.first { normalize($0.addressString ?? "") == target }
    }

    private static func matches(paired: PairedBluetoothDevice, endpoint: InputEndpoint) -> Bool {
        let uidNorm = normalize(endpoint.deviceUID)
        if !paired.normalizedAddress.isEmpty && uidNorm.contains(paired.normalizedAddress) {
            return true
        }
        return paired.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ==
            endpoint.rawName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    static func normalize(_ text: String) -> String {
        text.uppercased().filter { $0.isLetter || $0.isNumber }
    }
}
