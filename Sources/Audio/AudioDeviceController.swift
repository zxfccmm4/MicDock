import CoreAudio
import Foundation

enum AudioDeviceController {
    @discardableResult
    static func setDefaultInput(endpoint: InputEndpoint) -> Bool {
        var deviceID = endpoint.deviceID
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectSetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &addr,
            0,
            nil,
            size,
            &deviceID
        )
        guard status == noErr else { return false }

        if let dataSourceID = endpoint.dataSourceID {
            setDataSource(deviceID: endpoint.deviceID, dataSourceID: dataSourceID)
        }
        return true
    }

    @discardableResult
    static func setDataSource(deviceID: AudioDeviceID, dataSourceID: UInt32) -> Bool {
        var src = dataSourceID
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDataSource,
            mScope: kAudioDevicePropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(deviceID, &addr) else { return false }
        var settable: DarwinBoolean = false
        guard AudioObjectIsPropertySettable(deviceID, &addr, &settable) == noErr, settable.boolValue else {
            return false
        }
        let size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectSetPropertyData(deviceID, &addr, 0, nil, size, &src) == noErr
    }

    static func readControlState(for endpoint: InputEndpoint) -> DeviceControlState {
        let deviceID = endpoint.deviceID
        let volumeInfo = readVolume(deviceID: deviceID, channels: endpoint.inputChannels)
        let muteInfo = readHardwareMute(deviceID: deviceID, channels: endpoint.inputChannels)

        let savedSoftMuteVol = ConfigStore.shared.config.softMutedVolumes[endpoint.deviceUID]
        let isSoftMuted = (!muteInfo.supported && volumeInfo.settable && volumeInfo.value <= 0.001 && savedSoftMuteVol != nil)

        let effectiveMuted = muteInfo.supported ? muteInfo.isMuted : isSoftMuted
        let canMute = muteInfo.settable || volumeInfo.settable

        return DeviceControlState(
            volume: volumeInfo.value,
            isVolumeSettable: volumeInfo.settable,
            isMuted: effectiveMuted,
            isHardwareMuteSupported: muteInfo.settable,
            isSoftMuted: isSoftMuted,
            canMute: canMute
        )
    }

    @discardableResult
    static func setVolume(_ value: Float, for endpoint: InputEndpoint) -> Bool {
        let clamped = max(0.0, min(1.0, value))
        let deviceID = endpoint.deviceID
        let elements = writableVolumeElements(deviceID: deviceID, channels: endpoint.inputChannels)
        guard !elements.isEmpty else { return false }

        var succeeded = false
        var scalar = clamped
        let size = UInt32(MemoryLayout<Float32>.size)
        for el in elements {
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeInput,
                mElement: el
            )
            if AudioObjectSetPropertyData(deviceID, &addr, 0, nil, size, &scalar) == noErr {
                succeeded = true
            }
        }
        if succeeded && clamped > 0.01 {
            ConfigStore.shared.setSoftMutedVolume(nil, for: endpoint.deviceUID)
        }
        return succeeded
    }

    @discardableResult
    static func toggleMute(for endpoint: InputEndpoint) -> Bool {
        let state = readControlState(for: endpoint)
        return setMuted(!state.isMuted, for: endpoint)
    }

    @discardableResult
    static func setMuted(_ muted: Bool, for endpoint: InputEndpoint) -> Bool {
        let deviceID = endpoint.deviceID
        let muteElements = writableMuteElements(deviceID: deviceID, channels: endpoint.inputChannels)

        if !muteElements.isEmpty {
            var flag: UInt32 = muted ? 1 : 0
            let size = UInt32(MemoryLayout<UInt32>.size)
            var ok = false
            for el in muteElements {
                var addr = AudioObjectPropertyAddress(
                    mSelector: kAudioDevicePropertyMute,
                    mScope: kAudioDevicePropertyScopeInput,
                    mElement: el
                )
                if AudioObjectSetPropertyData(deviceID, &addr, 0, nil, size, &flag) == noErr {
                    ok = true
                }
            }
            if ok {
                ConfigStore.shared.setSoftMutedVolume(nil, for: endpoint.deviceUID)
                return true
            }
        }

        // Fallback when hardware mute isn't settable (common on AirPods / some USB mics)
        let currentVol = readVolume(deviceID: deviceID, channels: endpoint.inputChannels)
        guard currentVol.settable else { return false }

        if muted {
            let toSave = currentVol.value > 0.01 ? currentVol.value : 0.75
            ConfigStore.shared.setSoftMutedVolume(toSave, for: endpoint.deviceUID)
            return setVolume(0.0, for: endpoint)
        } else {
            let restore = ConfigStore.shared.config.softMutedVolumes[endpoint.deviceUID] ?? 0.75
            ConfigStore.shared.setSoftMutedVolume(nil, for: endpoint.deviceUID)
            return setVolume(restore, for: endpoint)
        }
    }

    // MARK: - Helpers

    private static func readVolume(deviceID: AudioDeviceID, channels: Int) -> (value: Float, settable: Bool) {
        let candidates = candidateElements(channels: channels)
        for el in candidates {
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeInput,
                mElement: el
            )
            guard AudioObjectHasProperty(deviceID, &addr) else { continue }
            var vol: Float32 = 0
            var size = UInt32(MemoryLayout<Float32>.size)
            guard AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, &vol) == noErr else { continue }
            var settable: DarwinBoolean = false
            AudioObjectIsPropertySettable(deviceID, &addr, &settable)
            return (max(0, min(1, vol)), settable.boolValue)
        }
        return (1.0, false)
    }

    private static func readHardwareMute(deviceID: AudioDeviceID, channels: Int) -> (supported: Bool, settable: Bool, isMuted: Bool) {
        let candidates = candidateElements(channels: channels)
        for el in candidates {
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyMute,
                mScope: kAudioDevicePropertyScopeInput,
                mElement: el
            )
            guard AudioObjectHasProperty(deviceID, &addr) else { continue }
            var flag: UInt32 = 0
            var size = UInt32(MemoryLayout<UInt32>.size)
            guard AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, &flag) == noErr else { continue }
            var settable: DarwinBoolean = false
            AudioObjectIsPropertySettable(deviceID, &addr, &settable)
            return (true, settable.boolValue, flag != 0)
        }
        return (false, false, false)
    }

    private static func writableVolumeElements(deviceID: AudioDeviceID, channels: Int) -> [AudioObjectPropertyElement] {
        var mainAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioDevicePropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        var mainSettable: DarwinBoolean = false
        if AudioObjectHasProperty(deviceID, &mainAddr),
           AudioObjectIsPropertySettable(deviceID, &mainAddr, &mainSettable) == noErr,
           mainSettable.boolValue {
            return [kAudioObjectPropertyElementMain]
        }

        var perChannel: [AudioObjectPropertyElement] = []
        for ch in 1...max(1, min(channels, 8)) {
            let el = AudioObjectPropertyElement(ch)
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeInput,
                mElement: el
            )
            var settable: DarwinBoolean = false
            if AudioObjectHasProperty(deviceID, &addr),
               AudioObjectIsPropertySettable(deviceID, &addr, &settable) == noErr,
               settable.boolValue {
                perChannel.append(el)
            }
        }
        return perChannel
    }

    private static func writableMuteElements(deviceID: AudioDeviceID, channels: Int) -> [AudioObjectPropertyElement] {
        var mainAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        var mainSettable: DarwinBoolean = false
        if AudioObjectHasProperty(deviceID, &mainAddr),
           AudioObjectIsPropertySettable(deviceID, &mainAddr, &mainSettable) == noErr,
           mainSettable.boolValue {
            return [kAudioObjectPropertyElementMain]
        }

        var perChannel: [AudioObjectPropertyElement] = []
        for ch in 1...max(1, min(channels, 8)) {
            let el = AudioObjectPropertyElement(ch)
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyMute,
                mScope: kAudioDevicePropertyScopeInput,
                mElement: el
            )
            var settable: DarwinBoolean = false
            if AudioObjectHasProperty(deviceID, &addr),
               AudioObjectIsPropertySettable(deviceID, &addr, &settable) == noErr,
               settable.boolValue {
                perChannel.append(el)
            }
        }
        return perChannel
    }

    private static func candidateElements(channels: Int) -> [AudioObjectPropertyElement] {
        var els: [AudioObjectPropertyElement] = [kAudioObjectPropertyElementMain]
        for ch in 1...max(1, min(channels, 4)) {
            els.append(AudioObjectPropertyElement(ch))
        }
        return els
    }
}
