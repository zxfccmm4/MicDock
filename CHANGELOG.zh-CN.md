# 更新日志

## 1.2.1 - 2027-01-01

### 修复
- 统一菜单栏弹窗模式切换栏（`优先级 | 按 App`）与设置窗口顶部标签栏的原生 Picker 样式（新增 `Theme.applyTabPickerStyle`）：两侧均为 `.large` 尺寸磨砂 **Liquid Glass** 胶囊滑块（在 macOS 27 通过动态 `role = .tabs` 保持与 Xcode 26 SDK 兼容，并在 macOS 26 非工具栏场景回退为中性材质，不再出现实心蓝色高亮条）。

## 1.2.0 - 2027-01-01

### 新功能
- 设置窗口顶部标签栏与菜单栏弹窗模式切换栏全部回归 **100% 原生 macOS 26 AppKit `NSSegmentedControl`**（`borderShape = .capsule`、`segmentStyle = .automatic`、系统原生 Liquid Glass 滑块）。
- 全新设计极简 **AppIcon**：深石墨色玻璃底托搭配磨砂银白电容话筒胶囊与单一翠青色实时指示竖条，小尺寸与大图下均清晰辨识。

### 修复
- 移除设置窗口与 `AboutViewController` 中的玻璃叠玻璃嵌套（改用原生 `.underWindowBackground` 窗口底材 + `SettingsSurfaceCardView` 分组卡片），彻底消除卡片内多余圆角边框与 Picker 文字被玻璃层遮挡的问题。

## 1.1.0 - 2027-01-01

### 新功能
- 新增纯 AppKit 版 **关于与开源授权** 标签页（`AboutViewController`，参考 `SteveMail` `AboutView` 结构）：支持点击图标弹性晃动彩蛋、一键复制版本号与系统诊断信息、隐私与权限说明弹窗、MIT 协议与图标致谢阅读弹窗，以及 `Made with love by Steve` 页脚彩蛋。
- 为「关于」与「联系与反馈」页面的每一行搭配真实官方品牌图标（**X**、**Telegram**、**Apple 邮件**、**GitHub**、**Swift**、**Apple** 与 **Open Source Initiative**）。
- 在菜单栏弹窗 `•••` 菜单与右键快捷菜单新增「关于 MicDock…」快捷入口。
- 全新设计 **AppIcon**：macOS 26 Liquid Glass 磨砂玻璃与拉丝钛金属电容话筒，搭配翠青色声波弧光与悬浮钛金属底座环。
- 重新绘制全部 **15 枚菜单栏模板图标**（统一光学粗细与留白比例，优化浅/深色菜单栏清晰度，包含带缺口静音斜杠、AirPods 4、AirPods Pro、头戴耳机、桌面麦、USB-C、45° 3.5mm 插头、带刘海 MacBook、灵动岛 iPhone、Soundbar 条形音箱、蓝牙、音箱与波形）。

## 1.0.0 - 2027-01-01

### 新功能
- 基于纯 **AppKit** 打造的 macOS 26 / 27 **Liquid Glass** 菜单栏话筒切换工具（`NSGlassEffectContainerView`、`NSGlassEffectView`、胶囊 `.glass` 控件，零 SwiftUI、零第三方依赖）。
- 通过 CoreAudio 实时监听并分类所有输入设备：AirPods、蓝牙耳机 / 条形音箱 / 蓝牙 LE 设备、Type-C / USB 话筒、3.5mm 外接插孔数据源、iPhone / iPad 连续互通麦克风及虚拟音频设备。
- 接入 CoreAudio 进程 API（`kAudioHardwarePropertyProcessObjectList` / `kAudioProcessPropertyIsRunningInput`）实时展示正在使用话筒的应用，并标注写死非默认设备的「固定设备」徽章。
- 通过 `IOBluetooth` 读取已配对但未连接的蓝牙音频设备，支持在菜单栏弹窗和设置页一键连接 / 断开。
- 支持双模式自动切换：**优先级 + 防抢占**（默认推荐）与 **按 App 规则切换**，自带防抖、冷却、手动锁定/解锁与最近 50 条切换日志。
- 实时 24 段输入电平条（仅在弹窗展开时采集，关闭即停，避免常亮橙色指示灯和锁定 AirPods 通话音质）、输入增益滑块与一键静音（硬件静音优先，不支持时自动回退为保存/归零/恢复音量）。
- 内置真实全彩实体设备产品图标，支持按型号自动匹配，并在编辑弹窗提供 18 种图标手动切换与自定义别名。
- 重构三标签设置窗口与居中浮动 Liquid Glass 导航栏：**设备与优先级**（拖拽排序、显示/隐藏开关、重命名/换图标）、**App 规则**（含空状态引导与模式提示）、**常规与日志**（支持 `SMAppService.mainApp` 开机自启）。
- 新增 GitHub Actions 自动构建脚本与发版工作流，每次代码推送到 `main` 自动打包通用架构（`arm64` + `x86_64`）DMG 并发布 Release。
