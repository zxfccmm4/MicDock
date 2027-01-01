import Foundation

struct DeviceIconOption: Equatable {
    let key: String
    let label: String
    let assetName: String
    let menuAssetName: String
}

enum DeviceIconResolver {
    static let allOptions: [DeviceIconOption] = [
        DeviceIconOption(key: "macbook", label: "MacBook Pro", assetName: "RealMacBookPro", menuAssetName: "MenuMacBook"),
        DeviceIconOption(key: "macStudio", label: "Mac Studio", assetName: "RealMacStudio", menuAssetName: "MenuDesktopMac"),
        DeviceIconOption(key: "iphone16Pro", label: "iPhone 16 Pro", assetName: "RealIPhone16Pro", menuAssetName: "MenuIPhonePro"),
        DeviceIconOption(key: "iphoneAir", label: "iPhone Air", assetName: "RealIPhoneAir", menuAssetName: "MenuIPhonePro"),
        DeviceIconOption(key: "ipadPro", label: "iPad Pro", assetName: "RealIPadPro", menuAssetName: "MenuIPhonePro"),
        DeviceIconOption(key: "airpods4", label: "AirPods 4", assetName: "RealAirPods4", menuAssetName: "MenuAirPods"),
        DeviceIconOption(key: "airpodsPro", label: "AirPods Pro", assetName: "RealAirPodsPro", menuAssetName: "MenuEarbuds"),
        DeviceIconOption(key: "airpodsMax", label: "AirPods Max", assetName: "RealAirPodsMax", menuAssetName: "MenuHeadphones"),
        DeviceIconOption(key: "headphones", label: "头戴耳机", assetName: "RealHeadphones", menuAssetName: "MenuHeadphones"),
        DeviceIconOption(key: "btHeadset", label: "蓝牙耳麦", assetName: "RealHeadset", menuAssetName: "MenuBluetooth"),
        DeviceIconOption(key: "soundbar", label: "Philips 音箱", assetName: "RealPhilipsSoundbar", menuAssetName: "MenuSoundbar"),
        DeviceIconOption(key: "homepod", label: "HomePod", assetName: "RealHomePod", menuAssetName: "MenuBluetoothSpeaker"),
        DeviceIconOption(key: "speaker", label: "蓝牙音箱", assetName: "RealSpeaker", menuAssetName: "MenuBluetoothSpeaker"),
        DeviceIconOption(key: "btAudio", label: "蓝牙设备", assetName: "RealBluetooth", menuAssetName: "MenuBluetooth"),
        DeviceIconOption(key: "studioMic", label: "桌面话筒", assetName: "RealStudioMic", menuAssetName: "MenuStudioMic"),
        DeviceIconOption(key: "usbc", label: "Type-C 接口", assetName: "RealUSBC", menuAssetName: "MenuUSBC"),
        DeviceIconOption(key: "jack35", label: "3.5mm 插头", assetName: "RealJack35", menuAssetName: "MenuJack35"),
        DeviceIconOption(key: "virtual", label: "虚拟音频", assetName: "RealVirtual", menuAssetName: "MenuVirtual")
    ]

    static func option(forKey key: String) -> DeviceIconOption? {
        allOptions.first { $0.key == key }
    }

    static func assetName(for endpoint: InputEndpoint) -> String {
        resolve(id: endpoint.id, name: endpoint.effectiveName, category: endpoint.category).assetName
    }

    static func menuAssetName(for endpoint: InputEndpoint) -> String {
        resolve(id: endpoint.id, name: endpoint.effectiveName, category: endpoint.category).menuAssetName
    }

    static func assetName(for paired: PairedBluetoothDevice) -> String {
        resolve(id: "bt:\(paired.normalizedAddress)", name: paired.name, category: paired.category).assetName
    }

    static func assetName(id: String, name: String, category: DeviceCategory) -> String {
        resolve(id: id, name: name, category: category).assetName
    }

    static func resolve(id: String, name: String, category: DeviceCategory) -> DeviceIconOption {
        if let customKey = ConfigStore.shared.config.customDeviceIcons[id],
           let found = option(forKey: customKey) {
            return found
        }
        return infer(name: name, category: category)
    }

    static func infer(name: String, category: DeviceCategory) -> DeviceIconOption {
        let lower = name.lowercased()

        // Apple physical device renders
        if lower.contains("airpods max") {
            return option(forKey: "airpodsMax")!
        }
        if lower.contains("airpods pro") {
            return option(forKey: "airpodsPro")!
        }
        if lower.contains("airpods") {
            return option(forKey: "airpods4")!
        }
        if lower.contains("homepod") {
            return option(forKey: "homepod")!
        }
        if lower.contains("ipad") {
            return option(forKey: "ipadPro")!
        }
        if lower.contains("iphone air") {
            return option(forKey: "iphoneAir")!
        }
        if lower.contains("iphone") {
            return option(forKey: "iphone16Pro")!
        }
        if lower.contains("imac") || lower.contains("mac studio") || lower.contains("mac mini") || lower.contains("mac pro") {
            return option(forKey: "macStudio")!
        }
        if lower.contains("macbook") {
            return option(forKey: "macbook")!
        }

        // Soundbars (exact real Philips TAB6305 cutout)
        if lower.contains("soundbar") || lower.contains("tab6305") ||
            (lower.contains("philips") && lower.contains("tab")) ||
            lower.contains("sonos beam") || lower.contains("sonos arc") ||
            lower.contains("条形音箱") || lower.contains("回音壁") {
            return option(forKey: "soundbar")!
        }

        // Headphones & headsets
        if lower.contains("headset") || lower.contains("耳麦") || lower.contains("jabra evolve") {
            return option(forKey: "btHeadset")!
        }
        if lower.contains("wh-") || lower.contains("xm3") || lower.contains("xm4") || lower.contains("xm5") ||
            lower.contains("qc35") || lower.contains("qc45") || lower.contains("quietcomfort") ||
            lower.contains("beats") || lower.contains("shokz") || lower.contains("headphone") ||
            lower.contains("耳机") {
            return option(forKey: "headphones")!
        }

        // Microphones (condenser / USB / wireless)
        if lower.contains("yeti") || lower.contains("shure") || lower.contains("sm7") ||
            lower.contains("rode") || lower.contains("nt-usb") || lower.contains("elgato") ||
            lower.contains("wave") || lower.contains("fifine") || lower.contains("maono") ||
            lower.contains("hyperx") || lower.contains("quadcast") || lower.contains("podmic") ||
            lower.contains("condenser") || lower.contains("dji mic") || lower.contains("mic") ||
            lower.contains("话筒") || lower.contains("麦克风") {
            if category == .usbMic || category == .other {
                return option(forKey: "studioMic")!
            }
        }

        switch category {
        case .airpods: return option(forKey: "airpods4")!
        case .bluetoothHeadset: return option(forKey: "headphones")!
        case .bluetoothSpeaker: return option(forKey: "speaker")!
        case .bluetoothDevice: return option(forKey: "btAudio")!
        case .usbMic: return option(forKey: "usbc")!
        case .jack35: return option(forKey: "jack35")!
        case .builtInMic: return option(forKey: "macbook")!
        case .continuity: return option(forKey: "iphone16Pro")!
        case .virtual: return option(forKey: "virtual")!
        case .other: return option(forKey: "studioMic")!
        }
    }
}
