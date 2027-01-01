<p align="center">
  <img src="Resources/Assets.xcassets/AppIcon.appiconset/icon_512x512@2x.png" alt="MicDock" width="112" height="112">
</p>

<h1 align="center">MicDock</h1>

<p align="center">
  <a href="README.md">English</a> · <strong>简体中文</strong>
</p>

<p align="center">
  <strong>原生 macOS 菜单栏话筒切换与占用监控工具</strong><br>
  纯 AppKit · macOS 26 / 27 Liquid Glass · 零第三方依赖 · 通用 DMG 自动发版
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Swift-5-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 5" />
  <img src="https://img.shields.io/badge/macOS-26.0%2B-000000?style=flat-square&logo=apple&logoColor=white" alt="macOS 26.0+" />
  <img src="https://img.shields.io/badge/UI-AppKit%20Liquid%20Glass-0A84FF?style=flat-square" alt="AppKit Liquid Glass" />
  <img src="https://img.shields.io/badge/Dependencies-0-success?style=flat-square" alt="Zero Dependencies" />
  <img src="https://img.shields.io/badge/License-MIT-blue?style=flat-square" alt="MIT License" />
  <img src="https://img.shields.io/github/actions/workflow/status/zxfccmm4/MicDock/release.yml?branch=main&style=flat-square&label=Build%20DMG" alt="Build Status" />
</p>

## ✨ 为什么选择 MicDock

macOS 在连接或断开 AirPods、蓝牙耳机/音箱、Type-C 话筒、3.5mm 外接麦以及 iPhone 连续互通麦克风时，经常把默认输入切到意想不到的设备。MicDock 常驻菜单栏，让你一眼看清当前话筒与正在用麦的应用，并按可控规则自动切换。

- **纯 AppKit，极简轻量** — 仅依赖 `AppKit`、`CoreAudio`、`AudioToolbox`、`AVFoundation`、`IOBluetooth` 与 `ServiceManagement`，无 SwiftUI 套壳、无内核扩展、无虚拟声卡驱动。
- **macOS 26 / 27 Liquid Glass 设计** — 原生使用 `NSGlassEffectContainerView`、`NSGlassEffectView`、`.glass` 圆形/胶囊控件，以及与红绿灯水平居中的浮动玻璃导航栏。
- **全新应用图标、菜单栏图标族与真实品牌图标** — 全新定制 **macOS 26 Liquid Glass 磨砂钛金属电容话筒 AppIcon**、重新绘制的 **15 枚统一光学粗细菜单栏模板图标**、真实全彩实体设备产品图，以及「关于」页内与现实一致的 **X、Telegram、Apple 邮件、GitHub、Swift、Apple 与开源协议** 官方图标。
- **克制的实时电平采集** — 24 段实时电平条**仅在菜单栏弹窗打开时采集、关闭即停**，避免后台常亮橙色麦克风指示灯，也不会把 AirPods 长时间锁在低音质通话模式。

## 核心功能

| 模块 | 能力说明 |
| --- | --- |
| **多类型输入设备** | 覆盖 AirPods、蓝牙耳机 / 条形音箱 / 蓝牙 LE 设备、Type-C / USB / Thunderbolt / AVB 话筒、3.5mm 插孔数据源（监听 `kAudioDevicePropertyJackIsConnected` 与 `kAudioDevicePropertyDataSource`）、iPhone / iPad 连续互通麦克风及虚拟设备。 |
| **用麦应用监控** | 通过 CoreAudio 进程 API（`kAudioProcessPropertyIsRunningInput` / `kAudioProcessPropertyDevices`）列出当前正在采集音频的应用及实际占用设备，对写死非默认设备的 App 标出「固定设备」。 |
| **已配对蓝牙管理** | 通过 `IOBluetooth` 读取已配对但未连接的蓝牙音频设备，支持在菜单栏弹窗和设置页直接一键连接 / 断开。 |
| **双模式自动切换** | 可在面板顶部随时切换「**优先级 + 防抢占**」（默认，拦截蓝牙重连抢麦）和「**按 App**」（命中应用开始用麦时临时切换，结束回退），自带防抖与冷却时间。 |
| **手动锁定覆盖** | 点击任意设备立即切换；锁定后自动规则不会打架，支持断开后自动恢复。 |
| **音量条、增益与静音** | 24 段实时 RMS/Peak 电平条、输入增益滑块（不支持软件增益时自动置灰）与一键静音（优先硬件 `kAudioDevicePropertyMute`，不支持时回退为保存/归零/恢复音量）。 |
| **设置、关于与切换日志** | 四标签居中浮动 Liquid Glass 导航栏：拖拽排序 + 别名/图标编辑器、App 规则（含空状态引导与模式提示条）、常规选项（`SMAppService.mainApp` 开机自启）与最近 50 条切换日志，以及参考 SteveMail 打造的 **关于与开源授权** 页面（含真实 X / Telegram / 邮件 / GitHub 图标、版本与系统信息一键复制、隐私说明、MIT 协议与资源致谢）。 |

## 边界与已知限制

- **无法获取 AirPods 入耳检测状态**：公开的 CoreAudio / `IOBluetooth` 接口不暴露佩戴检测，切换逻辑基于连接状态、插孔/数据源事件、活跃输入进程与规则判断。
- **仅能修改系统默认输入**：如果某会议软件、OBS 或网页在自身设置里固定选定了某个麦克风，MicDock 无法强行替换，但会提示它当前实际占用的设备。
- **蓝牙通话模式降音质**：只要系统激活蓝牙麦克风输入，蓝牙会从 A2DP 切到 HFP/SCO 通话模式。默认优先级将蓝牙放在有线 USB-C / 3.5mm 之后，并默认开启「防止蓝牙设备抢麦」。
- **Ad-hoc 本地签名**：Release 产物未做 Apple 公证，首次打开需执行一次 `xattr -cr`。

## 环境要求

- **系统**：macOS 26.0 及以上（使用 `NSGlassEffectView` 等 Liquid Glass 接口，需 Xcode 26 / 27 SDK 编译）。
- **权限**：
  - *麦克风*：仅在首次展开弹窗显示实时音量条时申请；拒绝授权不影响设备切换、增益/静音与用麦进程监控。
  - *蓝牙*：用于读取已配对蓝牙音频设备列表并提供一键连接/断开。
- **沙盒**：关闭 App Sandbox（用于切换系统默认设备、读取其他进程音频占用与 `IOBluetooth` 控制）。

## 下载与安装

前往 [Releases](https://github.com/zxfccmm4/MicDock/releases) 下载最新的通用架构（`arm64` + `x86_64`）DMG 安装包。每次向 `main` 推送代码或资源更新时，GitHub Actions 都会自动打包、打 Tag 并发布新版本（附 `SHA256SUMS.txt`）。

1. 打开 `MicDock-v<version>-macOS.dmg`，将 **MicDock.app** 拖入 `/Applications`（开启开机自启前需先放入此目录）。
2. 因安装包使用 Ad-hoc 签名，首次运行前在终端执行一次：
   ```sh
   xattr -cr /Applications/MicDock.app
   ```
3. 启动 **MicDock**，它只驻留在菜单栏（左键打开 Liquid Glass 面板，右键打开快捷静音/切换菜单）。

## 从源码构建

需要 Xcode 26 及以上版本与 [`xcodegen`](https://github.com/yonaskolb/XcodeGen)。

```sh
# 如未安装 xcodegen
brew install xcodegen

# 生成工程文件
xcodegen generate

# 编译本机 Release 版本
xcodebuild -project MicDock.xcodeproj -scheme MicDock -configuration Release -derivedDataPath build build

# 打包通用架构 DMG + SHA256SUMS.txt（输出到 dist/）
bash scripts/build-release.sh
```

## 架构与目录结构

```text
MicDock/
├── project.yml                         # XcodeGen 工程描述
├── Sources/
│   ├── App/
│   │   ├── main.swift                  # 纯 AppKit 启动入口
│   │   ├── AppDelegate.swift           # LSUIElement 生命周期与装配
│   │   └── Models.swift                # 设备、规则、配置与日志模型
│   ├── Audio/
│   │   ├── AudioMonitor.swift          # CoreAudio 设备、3.5mm 数据源与用麦进程监听
│   │   ├── AudioDeviceController.swift # 默认输入切换、增益调节与静音兜底
│   │   ├── BluetoothAudioManager.swift # IOBluetooth 已配对设备与一键连接/断开
│   │   └── InputLevelMeter.swift       # 仅弹窗打开时运行的 IOProc 电平采集
│   ├── Engine/
│   │   ├── ConfigStore.swift           # 按 DeviceUID 持久化的 UserDefaults JSON 存储
│   │   └── SwitchingEngine.swift       # 双模式切换引擎、防抖、冷却与防抢占
│   └── UI/
│       ├── Theme.swift                 # macOS 26 Liquid Glass 组件与徽章样式
│       ├── DeviceIconResolver.swift    # 机型图标匹配与手动覆写目录
│       ├── LevelMeterView.swift        # 24 段胶囊实时电平条
│       ├── StatusBarController.swift   # NSStatusItem、弹窗与右键快捷菜单
│       ├── PopoverViewController.swift # Control Center 风格毛玻璃弹窗
│       ├── SettingsWindowController.swift # 居中浮动玻璃标签栏、拖拽排序、规则与日志
│       └── AboutViewController.swift   # 作者信息、社交链接、隐私说明与开源许可
├── Resources/
│   ├── Assets.xcassets                 # 真实产品图标、菜单栏模板图与 AppIcon
│   ├── Info.plist                      # 由 XcodeGen 根据 project.yml 生成
│   └── ICON_CREDITS.md                 # 所有网络图标资源的来源与协议说明
├── scripts/
│   ├── build-release.sh                # 通用架构 Release 构建 + DMG + SHA256SUMS
│   └── extract-release-notes.py        # 更新日志 / 提交记录发布说明生成
└── .github/workflows/release.yml       # 推送 main 自动打包、打 Tag 与发布 Release
```

## 图标来源与开源协议

- 项目源码采用 [MIT License](LICENSE) 开源。
- 全部图标与产品图的来源及协议详见 [Resources/ICON_CREDITS.md](Resources/ICON_CREDITS.md)；Apple 与 Philips 相关产品图及商标归各自权利人所有。
