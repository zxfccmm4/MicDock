# Changelog

## 1.2.1 - 2027-01-01

### Fixes
- Unified the menu bar popover mode picker (`Priority | Per-App`) with the Settings toolbar tab picker via `Theme.applyTabPickerStyle`, rendering the same native frosted **Liquid Glass** capsule pill (`.large` control size, dynamic macOS 27 `role = .tabs` with Xcode 26 SDK compatibility and neutral macOS 26 fallback instead of solid opaque accent blue).

## 1.2.0 - 2027-01-01

### Features
- Switched both the Settings toolbar tab picker and the menu bar popover mode picker to **100% native macOS 26 AppKit `NSSegmentedControl`** (`borderShape = .capsule`, `segmentStyle = .automatic`, system Liquid Glass lens).
- Redesigned the **AppIcon** with a minimalist Cupertino-inspired frosted silver-white glass microphone capsule and electric-cyan/emerald live indicator bar over deep graphite-slate glass.

### Fixes
- Replaced nested `NSGlassEffectView` cards in Settings and `AboutViewController` with native macOS 26 System Settings grouped surface cards (`SettingsSurfaceCardView`) over `.underWindowBackground`, eliminating nested row bevel artifacts and invisible picker text.

## 1.1.0 - 2027-01-01

### Features
- Added a pure AppKit **About & Open Source Licenses** tab (`AboutViewController`) modeled after SteveMail's `AboutView`, with interactive app icon wiggle, one-click version & system diagnostics copy, privacy summary, MIT license & icon credits sheets, and a `Made with love by Steve` footer.
- Paired every About & Connect row with authentic real-world brand icons (**X**, **Telegram**, **Apple Mail**, **GitHub**, **Swift**, **Apple**, and **Open Source Initiative**).
- Added quick **About MicDock…** entries to both the popover `•••` menu and the status bar right-click menu.
- Redesigned the **AppIcon** as a bespoke macOS 26 Liquid Glass & brushed anodized titanium condenser microphone with glowing emerald-cyan waveform arcs and a floating titanium ring.
- Redesigned all **15 menu bar template icons** (`MenuMic`, `MenuMicMuted`, `MenuAirPods`, `MenuEarbuds`, `MenuHeadphones`, `MenuStudioMic`, `MenuUSBC`, `MenuJack35`, `MenuMacBook`, `MenuDesktopMac`, `MenuIPhonePro`, `MenuSoundbar`, `MenuBluetooth`, `MenuBluetoothSpeaker`, `MenuVirtual`) with unified optical weight and crisp light/dark menu bar legibility.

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
