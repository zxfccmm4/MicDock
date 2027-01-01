<p align="center">
  <img src="Resources/Assets.xcassets/AppIcon.appiconset/icon_512x512@2x.png" alt="MicDock" width="112" height="112">
</p>

<h1 align="center">MicDock</h1>

<p align="center">
  <strong>English</strong> · <a href="README.zh-CN.md">简体中文</a>
</p>

<p align="center">
  <strong>A native macOS menu bar microphone switcher &amp; activity monitor</strong><br>
  Pure AppKit · macOS 26 / 27 Liquid Glass · Zero third-party dependencies · Local / Unsigned DMG
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Swift-5-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 5" />
  <img src="https://img.shields.io/badge/macOS-26.0%2B-000000?style=flat-square&logo=apple&logoColor=white" alt="macOS 26.0+" />
  <img src="https://img.shields.io/badge/UI-AppKit%20Liquid%20Glass-0A84FF?style=flat-square" alt="AppKit Liquid Glass" />
  <img src="https://img.shields.io/badge/Dependencies-0-success?style=flat-square" alt="Zero Dependencies" />
  <img src="https://img.shields.io/badge/License-MIT-blue?style=flat-square" alt="MIT License" />
  <img src="https://img.shields.io/github/actions/workflow/status/zxfccmm4/MicDock/release.yml?branch=main&style=flat-square&label=Build%20DMG" alt="Build Status" />
</p>

## ✨ Why MicDock

macOS frequently switches the default microphone unpredictably—especially when AirPods, Bluetooth speakers/soundbars, USB-C mics, 3.5mm headsets, or Continuity iPhone microphones connect and disconnect. MicDock gives you instant visibility and deterministic control from the menu bar.

- **Pure AppKit, zero bloat** — built strictly on `AppKit`, `CoreAudio`, `AudioToolbox`, `AVFoundation`, `IOBluetooth`, and `ServiceManagement`. No SwiftUI wrapper, no Electron, no kernel extensions, no virtual audio drivers.
- **macOS 26 / 27 Liquid Glass** — uses native `NSGlassEffectContainerView`, `NSGlassEffectView`, `.glass` capsule/circle controls, and a centered floating Liquid Glass navigation bar aligned with the window traffic lights.
- **Real hardware & brand icons** — full-color physical device renders (MacBook Pro, Mac Studio, iPhone 16 Pro, iPhone Air, iPad Pro, AirPods 4 / Pro / Max, HomePod, Philips TAB6305 Soundbar, studio microphones, 3.5mm cables, headsets, virtual devices), a **custom-designed 15-icon optical-weight-unified menu bar family**, and official brand icons for **X, Telegram, Apple Mail, GitHub, Swift, Apple, and Open Source Initiative** inside the About page.
- **Smart & safe metering** — the live 24-segment level meter runs **only while the popover is open**, preventing permanent orange microphone dots and stopping AirPods from getting trapped in low-quality HFP call mode.

## Features

| Area | Capabilities |
| --- | --- |
| **Input Devices** | AirPods, Bluetooth headsets / soundbars / BLE devices, Type-C / USB / Thunderbolt / AVB mics, 3.5mm jack data sources (`kAudioDevicePropertyJackIsConnected` + `kAudioDevicePropertyDataSource`), Continuity iPhone / iPad mics, and virtual devices. |
| **Active Mic Monitor** | Shows every process currently capturing audio input via CoreAudio Process API (`kAudioProcessPropertyIsRunningInput` / `kAudioProcessPropertyDevices`), flagging apps that hardcode a non-default device. |
| **Paired Bluetooth** | Lists paired-but-offline Bluetooth audio devices via `IOBluetooth` with one-click connect / disconnect from both the popover and Settings. |
| **Dual Switching Modes** | Toggle anytime between **Priority + Anti-Hijack** (default, blocks Bluetooth auto-hijack with debounce & cooldown) and **Per-App Rules** (switches temporarily when a matched app uses input). |
| **Manual Override** | Click any device to switch immediately; lock the selection so rules won't fight you, with optional auto-unlock on disconnect. |
| **Level Meter, Gain & Mute** | 24-segment live RMS/peak meter, input gain slider (gracefully disabled if non-settable), and one-click mute (`kAudioDevicePropertyMute` with volume save/zero/restore fallback). |
| **Settings, About & Logs** | Four-tab window with centered floating Liquid Glass navigation bar: drag-and-drop priority sorting + rename/icon picker, per-app rules, general options (launch at login via `SMAppService.mainApp`) + 50-entry switch log, and an **About & Open Source** tab featuring real X, Telegram, Mail & GitHub icons, version/system-info copy, privacy summary, MIT license, and icon credits. |

## Honest Scope & Limitations

- **No AirPods in-ear detection**: Public CoreAudio and `IOBluetooth` APIs do not expose AirPods ear-detection state. Switching uses connection state, jack/data-source events, active input processes, and configured rules.
- **System default input only**: CoreAudio only controls the system default input device. Apps that explicitly pin a microphone internally (e.g., Zoom, OBS, or browser tabs) cannot be overridden externally; MicDock highlights them with a `固定设备` badge.
- **Bluetooth HFP call-quality drop**: Whenever macOS activates a Bluetooth microphone input, the codec switches from A2DP to HFP/SCO. MicDock defaults Bluetooth priority below wired USB-C / 3.5mm mics and lets you block Bluetooth auto-hijack.
- **Ad-hoc local signing**: Release DMGs are ad-hoc signed without Apple notarization. See Gatekeeper instructions below.

## Requirements

- **OS**: macOS 26.0 or later (built with Xcode 26 / 27 SDK for `NSGlassEffectView` and Liquid Glass controls).
- **Permissions**:
  - *Microphone*: requested only the first time you open the popover for live level metering. Switching, mute/gain, and active-app display work even without it.
  - *Bluetooth*: used only to read paired Bluetooth audio devices and provide one-click connect/disconnect.
- **Sandboxing**: App Sandbox is disabled (required for CoreAudio device switching, process inspection, and `IOBluetooth` control).

## Installation & Releases

Download the latest Universal (`arm64` + `x86_64`) DMG from [Releases](https://github.com/zxfccmm4/MicDock/releases). Every push with code or asset changes to `main` automatically builds, tags, and publishes a new release via GitHub Actions with `SHA256SUMS.txt`.

1. Open `MicDock-v<version>-macOS.dmg` and drag **MicDock.app** into `/Applications` (required for Launch at Login).
2. Because the DMG is ad-hoc signed, remove the quarantine attribute once before the first launch:
   ```sh
   xattr -cr /Applications/MicDock.app
   ```
3. Launch **MicDock** — it lives in your menu bar (left-click opens the Liquid Glass popover; right-click opens the quick menu).

## Build from Source

Requires Xcode 26 or later and [`xcodegen`](https://github.com/yonaskolb/XcodeGen).

```sh
# Install xcodegen if needed
brew install xcodegen

# Generate MicDock.xcodeproj
xcodegen generate

# Build Release app (local architecture)
xcodebuild -project MicDock.xcodeproj -scheme MicDock -configuration Release -derivedDataPath build build

# Build Universal Release DMG + SHA256SUMS.txt (output in dist/)
bash scripts/build-release.sh
```

## Architecture & Project Layout

```text
MicDock/
├── project.yml                         # XcodeGen project specification
├── Sources/
│   ├── App/
│   │   ├── main.swift                  # Pure AppKit entry point
│   │   ├── AppDelegate.swift           # LSUIElement lifecycle & wiring
│   │   └── Models.swift                # Endpoints, rules, config & logs
│   ├── Audio/
│   │   ├── AudioMonitor.swift          # CoreAudio devices, 3.5mm jack/sources & active apps
│   │   ├── AudioDeviceController.swift # Default switch, gain & mute with fallback
│   │   ├── BluetoothAudioManager.swift # IOBluetooth paired device list & connect/disconnect
│   │   └── InputLevelMeter.swift       # Popover-only CoreAudio IOProc RMS/peak meter
│   ├── Engine/
│   │   ├── ConfigStore.swift           # UserDefaults JSON persistence keyed by DeviceUID
│   │   └── SwitchingEngine.swift       # Priority/anti-hijack & per-app rule engine
│   └── UI/
│       ├── Theme.swift                 # macOS 26 Liquid Glass tokens & badge helper
│       ├── DeviceIconResolver.swift    # Model inference & manual icon override catalog
│       ├── LevelMeterView.swift        # 24-segment capsule input level meter
│       ├── StatusBarController.swift   # NSStatusItem, popover & right-click quick menu
│       ├── PopoverViewController.swift # Control Center–style glass popover
│       ├── SettingsWindowController.swift # Floating glass tabs, drag-sort, rules & logs
│       └── AboutViewController.swift   # Author info, social links, privacy & MIT licenses
├── Resources/
│   ├── Assets.xcassets                 # Real product renders, menu bar templates & AppIcon
│   ├── Info.plist                      # Generated by XcodeGen from project.yml
│   └── ICON_CREDITS.md                 # Attribution for all downloaded icon resources
├── scripts/
│   ├── build-release.sh                # Universal Release build + DMG + SHA256SUMS
│   └── extract-release-notes.py        # Changelog / commit release notes extractor
└── .github/workflows/release.yml       # Auto build, tag & GitHub Release on push to main
```

## Icon Credits & License

- Source code is licensed under the [MIT License](LICENSE).
- All icon assets and product renders are credited in [Resources/ICON_CREDITS.md](Resources/ICON_CREDITS.md). Apple and Philips hardware imagery and trademarks belong to their respective owners.
