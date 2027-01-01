# Changelog

## 1.0.0 - 2027-01-01

### Features
- Native pure AppKit menu bar utility designed for macOS 26 / 27 Liquid Glass (`NSGlassEffectContainerView`, `NSGlassEffectView`, capsule `.glass` controls, zero SwiftUI, zero third-party dependencies).
- Real-time CoreAudio input device enumeration covering AirPods, Bluetooth headsets / soundbars / BLE devices, Type-C / USB microphones, 3.5mm jack data sources, Continuity iPhone / iPad microphones, and virtual audio devices.
- Live active-microphone process detection via CoreAudio Process API (`kAudioHardwarePropertyProcessObjectList` / `kAudioProcessPropertyIsRunningInput`) with hardcoded-device warning badges.
- Paired offline Bluetooth audio device list via `IOBluetooth` with one-click connect / disconnect directly from both the menu bar popover and Settings.
- Dual switching modes selectable by the user: **Priority + Anti-Hijack** (default) and **Per-App Rules**, with debounce, cooldown, manual lock / unlock, and a 50-entry switch log.
- Real-time 24-segment input level meter (runs strictly while the popover is visible to avoid persistent orange mic indicators or forcing AirPods into HFP call mode), input gain slider, and one-click mute with volume-save fallback.
- Full-color physical device product icons with automatic model inference and an 18-icon manual picker plus custom device aliases.
- Three-tab Settings window with centered floating Liquid Glass navigation bar: **Devices & Priority** (drag-and-drop reordering, visibility toggles, rename / icon picker), **App Rules**, and **General & Logs** (launch at login via `SMAppService.mainApp`).
- Automated GitHub Actions workflow building Universal (`arm64` + `x86_64`) macOS DMG packages and publishing GitHub Releases on code updates.
