import AVFoundation
import CoreAudio
import Foundation
import os

/// Captures input RMS/peak directly via CoreAudio IOProc ONLY while the popover is open.
/// Never runs in background, so AirPods stay in high-quality A2DP mode and no orange mic dot persists.
final class InputLevelMeter {
    var onLevelUpdate: ((Float, Float) -> Void)?
    var onPermissionChange: ((MicPermissionState) -> Void)?

    private let levelState = OSAllocatedUnfairLock(initialState: LevelBuffer())
    private var currentDeviceID: AudioDeviceID = kAudioObjectUnknown
    private var ioProcID: AudioDeviceIOProcID?
    private var uiTimer: Timer?
    private var smoothedLevel: Float = 0
    private var decayingPeak: Float = 0
    private var isActive = false

    private struct LevelBuffer {
        var rms: Float = 0
        var peak: Float = 0
    }

    static var permissionState: MicPermissionState {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: return .authorized
        case .notDetermined: return .notDetermined
        case .denied, .restricted: return .denied
        @unknown default: return .denied
        }
    }

    func start(deviceID: AudioDeviceID) {
        guard deviceID != kAudioObjectUnknown else {
            stop()
            return
        }

        let status = Self.permissionState
        if status == .notDetermined {
            onPermissionChange?(.notDetermined)
            AVCaptureDevice.requestAccess(for: .audio) { [weak self] granted in
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.onPermissionChange?(granted ? .authorized : .denied)
                    if granted && self.isActive {
                        self.attachIOProc(to: deviceID)
                    }
                }
            }
            isActive = true
            return
        }

        onPermissionChange?(status)
        guard status == .authorized else {
            stop()
            return
        }

        if isActive && currentDeviceID == deviceID && ioProcID != nil {
            return
        }

        isActive = true
        attachIOProc(to: deviceID)
    }

    func switchDevice(to deviceID: AudioDeviceID) {
        guard isActive else { return }
        guard deviceID != currentDeviceID else { return }
        detachIOProc()
        if deviceID != kAudioObjectUnknown && Self.permissionState == .authorized {
            attachIOProc(to: deviceID)
        }
    }

    func stop() {
        isActive = false
        uiTimer?.invalidate()
        uiTimer = nil
        detachIOProc()
        smoothedLevel = 0
        decayingPeak = 0
        levelState.withLock { $0 = LevelBuffer() }
        onLevelUpdate?(0, 0)
    }

    deinit {
        stop()
    }

    private func attachIOProc(to deviceID: AudioDeviceID) {
        detachIOProc()
        guard deviceID != kAudioObjectUnknown else { return }

        var procID: AudioDeviceIOProcID?
        let stateRef = levelState
        let status = AudioDeviceCreateIOProcIDWithBlock(
            &procID,
            deviceID,
            nil
        ) { _, inInputData, _, _, _ in
            let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: inInputData))
            var sumSquares: Double = 0
            var maxAbs: Float = 0
            var totalSamples = 0

            for buf in buffers {
                guard let mData = buf.mData, buf.mDataByteSize > 0 else { continue }
                let sampleCount = Int(buf.mDataByteSize) / MemoryLayout<Float>.size
                guard sampleCount > 0 else { continue }
                let ptr = mData.assumingMemoryBound(to: Float.self)
                for i in 0..<sampleCount {
                    let s = ptr[i]
                    let absVal = abs(s)
                    if absVal > maxAbs { maxAbs = absVal }
                    sumSquares += Double(s * s)
                }
                totalSamples += sampleCount
            }

            let rms: Float = totalSamples > 0 ? Float(sqrt(sumSquares / Double(totalSamples))) : 0
            // Map dBFS (-54dB ... 0dB) smoothly to 0...1 for visual responsiveness
            let rmsNorm = Self.normalizeDB(rms)
            let peakNorm = Self.normalizeDB(maxAbs)

            stateRef.withLock { state in
                state.rms = max(rmsNorm, state.rms * 0.65)
                state.peak = max(peakNorm, state.peak * 0.85)
            }
        }

        guard status == noErr, let createdProc = procID else {
            return
        }

        let startStatus = AudioDeviceStart(deviceID, createdProc)
        guard startStatus == noErr else {
            AudioDeviceDestroyIOProcID(deviceID, createdProc)
            return
        }

        currentDeviceID = deviceID
        ioProcID = createdProc

        uiTimer?.invalidate()
        uiTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            self?.tickUI()
        }
    }

    private func detachIOProc() {
        if let ioProcID, currentDeviceID != kAudioObjectUnknown {
            AudioDeviceStop(currentDeviceID, ioProcID)
            AudioDeviceDestroyIOProcID(currentDeviceID, ioProcID)
        }
        ioProcID = nil
        currentDeviceID = kAudioObjectUnknown
    }

    private func tickUI() {
        let raw = levelState.withLock { state -> LevelBuffer in
            let current = state
            state.rms *= 0.80
            state.peak *= 0.88
            return current
        }

        if raw.rms > smoothedLevel {
            smoothedLevel = smoothedLevel * 0.35 + raw.rms * 0.65
        } else {
            smoothedLevel = smoothedLevel * 0.78 + raw.rms * 0.22
        }

        if raw.peak > decayingPeak {
            decayingPeak = raw.peak
        } else {
            decayingPeak = max(smoothedLevel, decayingPeak - 0.025)
        }

        onLevelUpdate?(smoothedLevel, decayingPeak)
    }

    private static func normalizeDB(_ linear: Float) -> Float {
        guard linear > 0.00001 else { return 0 }
        let db = 20.0 * log10(linear)
        let minDB: Float = -54.0
        let maxDB: Float = 0.0
        return max(0.0, min(1.0, (db - minDB) / (maxDB - minDB)))
    }
}
