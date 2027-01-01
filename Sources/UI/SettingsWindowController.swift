import AppKit
import ServiceManagement
import UniformTypeIdentifiers

private let dragEndpointPasteboardType = NSPasteboard.PasteboardType("local.micdock.endpoint-row")

/// Floating centered macOS 26 Liquid Glass tab bar aligned directly with the window traffic lights.
private final class FloatingTabBarView: NSView {
    struct Item {
        let id: String
        let title: String
        let iconName: String
    }

    var onSelect: ((String) -> Void)?
    private var buttons: [String: NSButton] = [:]
    private(set) var selectedID: String

    init(items: [Item], selectedID: String) {
        self.selectedID = selectedID
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let glass = Theme.makeGlassCard(style: .regular, cornerRadius: 17)
        let inner = NSView()
        Theme.embed(inner, in: glass)
        addSubview(glass)

        let stack = NSStackView()
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 4
        inner.addSubview(stack)

        for item in items {
            let btn = NSButton()
            btn.translatesAutoresizingMaskIntoConstraints = false
            btn.bezelStyle = .glass
            btn.borderShape = .capsule
            btn.isBordered = true
            btn.title = item.title
            let img = NSImage(named: item.iconName)
            img?.isTemplate = true
            img?.size = NSSize(width: 14, height: 14)
            btn.image = img
            btn.imagePosition = .imageLeading
            btn.imageHugsTitle = true
            btn.font = .systemFont(ofSize: 12, weight: .medium)
            btn.controlSize = .regular
            btn.identifier = NSUserInterfaceItemIdentifier(item.id)
            btn.target = self
            btn.action = #selector(handleTap(_:))
            NSLayoutConstraint.activate([
                btn.heightAnchor.constraint(equalToConstant: 28),
                btn.widthAnchor.constraint(greaterThanOrEqualToConstant: item.title.count <= 2 ? 72 : 84)
            ])
            buttons[item.id] = btn
            stack.addArrangedSubview(btn)
        }

        NSLayoutConstraint.activate([
            glass.leadingAnchor.constraint(equalTo: leadingAnchor),
            glass.trailingAnchor.constraint(equalTo: trailingAnchor),
            glass.topAnchor.constraint(equalTo: topAnchor),
            glass.bottomAnchor.constraint(equalTo: bottomAnchor),
            glass.heightAnchor.constraint(equalToConstant: 36),

            stack.leadingAnchor.constraint(equalTo: inner.leadingAnchor, constant: 4),
            stack.trailingAnchor.constraint(equalTo: inner.trailingAnchor, constant: -4),
            stack.topAnchor.constraint(equalTo: inner.topAnchor, constant: 4),
            stack.bottomAnchor.constraint(equalTo: inner.bottomAnchor, constant: -4)
        ])

        updateSelection(selectedID)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func updateSelection(_ id: String) {
        selectedID = id
        for (key, btn) in buttons {
            let isActive = (key == id)
            btn.isBordered = isActive
            btn.bezelColor = isActive ? .controlAccentColor : nil
            btn.contentTintColor = isActive ? .white : .secondaryLabelColor
            btn.font = .systemFont(ofSize: 12, weight: isActive ? .semibold : .medium)
        }
    }

    @objc private func handleTap(_ sender: NSButton) {
        guard let id = sender.identifier?.rawValue else { return }
        updateSelection(id)
        onSelect?(id)
    }
}

final class SettingsWindowController: NSWindowController, NSToolbarDelegate {
    private enum Tab: String, CaseIterable {
        case devices = "devices"
        case rules = "rules"
        case general = "general"
        case about = "about"

        var title: String {
            switch self {
            case .devices: return "设备与优先级"
            case .rules: return "App 规则"
            case .general: return "常规与日志"
            case .about: return "关于"
            }
        }

        var iconName: String {
            switch self {
            case .devices: return "IconMicOn"
            case .rules: return "IconRules"
            case .general: return "IconSettings"
            case .about: return "IconInfo"
            }
        }
    }

    private let monitor: AudioMonitor
    private let engine: SwitchingEngine

    private var tabBar: FloatingTabBarView!
    private let contentHost = NSView()

    private lazy var devicesVC = DevicesSettingsViewController(monitor: monitor)
    private lazy var rulesVC = RulesSettingsViewController(monitor: monitor, engine: engine)
    private lazy var generalVC = GeneralSettingsViewController()
    private lazy var aboutVC = AboutViewController()

    init(monitor: AudioMonitor, engine: SwitchingEngine) {
        self.monitor = monitor
        self.engine = engine

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 690, height: 526),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "MicDock 设置"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.toolbarStyle = .unified
        window.isMovableByWindowBackground = true
        window.minSize = NSSize(width: 620, height: 460)
        window.center()
        window.isReleasedWhenClosed = false

        super.init(window: window)

        let rootGlass = Theme.makeGlassCard(style: .regular, cornerRadius: 0)
        let rootInner = NSView()
        Theme.embed(rootInner, in: rootGlass)
        window.contentView = rootGlass

        let tabItems = Tab.allCases.map { FloatingTabBarView.Item(id: $0.rawValue, title: $0.title, iconName: $0.iconName) }
        tabBar = FloatingTabBarView(items: tabItems, selectedID: Tab.devices.rawValue)
        tabBar.onSelect = { [weak self] id in
            guard let tab = Tab(rawValue: id) else { return }
            self?.switchTab(tab)
        }

        // Empty unified toolbar anchors macOS 26/27 traffic lights at exact concentric (19, 19) position
        // and hosts the floating pill tab bar via centeredItemIdentifiers for 100% reliable hit-testing.
        let toolbar = NSToolbar(identifier: "local.micdock.settings.toolbar.v2")
        toolbar.delegate = self
        toolbar.allowsUserCustomization = false
        toolbar.displayMode = .iconOnly
        toolbar.centeredItemIdentifiers = [.init("floatingTabs")]
        window.toolbar = toolbar

        contentHost.translatesAutoresizingMaskIntoConstraints = false
        rootInner.addSubview(contentHost)

        let topAnchor: NSLayoutYAxisAnchor = (window.contentLayoutGuide as? NSLayoutGuide)?.topAnchor ?? rootInner.topAnchor
        NSLayoutConstraint.activate([
            contentHost.leadingAnchor.constraint(equalTo: rootInner.leadingAnchor),
            contentHost.trailingAnchor.constraint(equalTo: rootInner.trailingAnchor),
            contentHost.topAnchor.constraint(equalTo: topAnchor),
            contentHost.bottomAnchor.constraint(equalTo: rootInner.bottomAnchor)
        ])

        switchTab(.devices)
    }

    // MARK: - NSToolbarDelegate

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.init("floatingTabs")]
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.init("floatingTabs")]
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        guard itemIdentifier.rawValue == "floatingTabs" else { return nil }
        let item = NSToolbarItem(itemIdentifier: itemIdentifier)
        item.view = tabBar
        item.isBordered = false
        return item
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func showAndActivate(tab: String? = nil) {
        BluetoothAudioManager.shared.refreshPairedDevices()
        if let tab, let t = Tab(rawValue: tab) {
            switchTab(t)
        }
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        devicesVC.reload()
        rulesVC.reload()
        generalVC.reload()
    }

    private func switchTab(_ tab: Tab) {
        tabBar.updateSelection(tab.rawValue)

        let targetVC: NSViewController
        switch tab {
        case .devices: targetVC = devicesVC
        case .rules: targetVC = rulesVC
        case .general: targetVC = generalVC
        case .about: targetVC = aboutVC
        }

        contentHost.subviews.forEach { $0.removeFromSuperview() }
        let v = targetVC.view
        v.translatesAutoresizingMaskIntoConstraints = false
        contentHost.addSubview(v)
        NSLayoutConstraint.activate([
            v.leadingAnchor.constraint(equalTo: contentHost.leadingAnchor),
            v.trailingAnchor.constraint(equalTo: contentHost.trailingAnchor),
            v.topAnchor.constraint(equalTo: contentHost.topAnchor),
            v.bottomAnchor.constraint(equalTo: contentHost.bottomAnchor)
        ])
    }
}

// MARK: - Shared Helpers

private func makeHairlineDivider() -> NSView {
    let line = NSView()
    line.translatesAutoresizingMaskIntoConstraints = false
    line.wantsLayer = true
    line.layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.10).cgColor
    line.heightAnchor.constraint(equalToConstant: 0.5).isActive = true
    return line
}

private func makeSettingsHeader(title: String, subtitle: String) -> NSView {
    let container = NSView()
    container.translatesAutoresizingMaskIntoConstraints = false

    let t = NSTextField(labelWithString: title)
    t.translatesAutoresizingMaskIntoConstraints = false
    t.font = .systemFont(ofSize: 16, weight: .semibold)
    t.textColor = .labelColor

    let s = NSTextField(wrappingLabelWithString: subtitle)
    s.translatesAutoresizingMaskIntoConstraints = false
    s.font = .systemFont(ofSize: 12, weight: .regular)
    s.textColor = .secondaryLabelColor

    container.addSubview(t)
    container.addSubview(s)
    NSLayoutConstraint.activate([
        t.leadingAnchor.constraint(equalTo: container.leadingAnchor),
        t.topAnchor.constraint(equalTo: container.topAnchor),
        t.trailingAnchor.constraint(lessThanOrEqualTo: container.trailingAnchor),

        s.leadingAnchor.constraint(equalTo: container.leadingAnchor),
        s.topAnchor.constraint(equalTo: t.bottomAnchor, constant: 3),
        s.trailingAnchor.constraint(equalTo: container.trailingAnchor),
        s.bottomAnchor.constraint(equalTo: container.bottomAnchor)
    ])
    return container
}

// MARK: - Device Rename & Icon Picker Sheet

private final class DeviceEditSheetController: NSWindowController {
    private let deviceID: String
    private let originalName: String
    private let category: DeviceCategory
    private var selectedIconKey: String
    private var aliasField: NSTextField!
    private var iconButtons: [String: NSButton] = [:]

    init(deviceID: String, originalName: String, category: DeviceCategory) {
        self.deviceID = deviceID
        self.originalName = originalName
        self.category = category
        self.selectedIconKey = DeviceIconResolver.resolve(id: deviceID, name: originalName, category: category).key

        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 512, height: 388),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        panel.title = "编辑设备外观"
        super.init(window: panel)
        buildContent(in: panel)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func buildContent(in panel: NSPanel) {
        let root = NSView(frame: panel.contentRect(forFrameRect: panel.frame))
        panel.contentView = root

        let header = NSTextField(labelWithString: "自定义名称与图标")
        header.translatesAutoresizingMaskIntoConstraints = false
        header.font = .systemFont(ofSize: 15, weight: .semibold)

        let origLbl = NSTextField(labelWithString: "原始设备：\(originalName)")
        origLbl.translatesAutoresizingMaskIntoConstraints = false
        origLbl.font = .systemFont(ofSize: 11.5)
        origLbl.textColor = .secondaryLabelColor
        origLbl.lineBreakMode = .byTruncatingTail

        aliasField = NSTextField()
        aliasField.translatesAutoresizingMaskIntoConstraints = false
        aliasField.placeholderString = originalName
        aliasField.stringValue = ConfigStore.shared.config.deviceAliases[deviceID] ?? ""

        let iconHeader = NSTextField(labelWithString: "选择设备图标")
        iconHeader.translatesAutoresizingMaskIntoConstraints = false
        iconHeader.font = .systemFont(ofSize: 12, weight: .semibold)
        iconHeader.textColor = .secondaryLabelColor

        let grid = NSGridView()
        grid.translatesAutoresizingMaskIntoConstraints = false
        grid.rowSpacing = 8
        grid.columnSpacing = 8

        let cols = 6
        let options = DeviceIconResolver.allOptions
        var rows: [[NSView]] = []
        var currentRow: [NSView] = []
        for opt in options {
            let btn = NSButton()
            btn.translatesAutoresizingMaskIntoConstraints = false
            btn.bezelStyle = .glass
            btn.borderShape = .roundedRectangle
            let iconImg = NSImage(named: opt.assetName)
            iconImg?.size = NSSize(width: 28, height: 28)
            btn.image = iconImg
            btn.imageScaling = .scaleProportionallyDown
            btn.imagePosition = .imageAbove
            btn.title = opt.label
            btn.font = .systemFont(ofSize: 9.0, weight: .medium)
            btn.toolTip = opt.label
            btn.identifier = NSUserInterfaceItemIdentifier(opt.key)
            btn.target = self
            btn.action = #selector(handlePickIcon(_:))
            NSLayoutConstraint.activate([
                btn.widthAnchor.constraint(equalToConstant: 72),
                btn.heightAnchor.constraint(equalToConstant: 58)
            ])
            iconButtons[opt.key] = btn
            currentRow.append(btn)
            if currentRow.count == cols {
                rows.append(currentRow)
                currentRow = []
            }
        }
        if !currentRow.isEmpty {
            rows.append(currentRow)
        }
        for r in rows {
            grid.addRow(with: r)
        }
        updateSelectedIconHighlight()

        let resetBtn = Theme.makeCapsuleGlassButton(title: "恢复默认", target: self, action: #selector(handleReset))
        let cancelBtn = Theme.makeCapsuleGlassButton(title: "取消", target: self, action: #selector(handleCancel))
        let saveBtn = Theme.makeCapsuleGlassButton(title: "保存", tintColor: .controlAccentColor, target: self, action: #selector(handleSave))

        root.addSubview(header)
        root.addSubview(origLbl)
        root.addSubview(aliasField)
        root.addSubview(iconHeader)
        root.addSubview(grid)
        root.addSubview(resetBtn)
        root.addSubview(cancelBtn)
        root.addSubview(saveBtn)

        NSLayoutConstraint.activate([
            header.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 20),
            header.topAnchor.constraint(equalTo: root.topAnchor, constant: 18),

            origLbl.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 20),
            origLbl.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -20),
            origLbl.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 4),

            aliasField.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 20),
            aliasField.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -20),
            aliasField.topAnchor.constraint(equalTo: origLbl.bottomAnchor, constant: 10),

            iconHeader.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 20),
            iconHeader.topAnchor.constraint(equalTo: aliasField.bottomAnchor, constant: 14),

            grid.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 20),
            grid.topAnchor.constraint(equalTo: iconHeader.bottomAnchor, constant: 8),

            resetBtn.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 20),
            resetBtn.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -16),

            saveBtn.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -20),
            saveBtn.centerYAnchor.constraint(equalTo: resetBtn.centerYAnchor),

            cancelBtn.trailingAnchor.constraint(equalTo: saveBtn.leadingAnchor, constant: -8),
            cancelBtn.centerYAnchor.constraint(equalTo: resetBtn.centerYAnchor)
        ])
    }

    private func updateSelectedIconHighlight() {
        for (key, btn) in iconButtons {
            let isSel = (key == selectedIconKey)
            btn.bezelColor = isSel ? Theme.accentColor(for: category) : nil
        }
    }

    @objc private func handlePickIcon(_ sender: NSButton) {
        guard let key = sender.identifier?.rawValue else { return }
        selectedIconKey = key
        updateSelectedIconHighlight()
    }

    @objc private func handleReset() {
        ConfigStore.shared.setAlias(deviceID, alias: nil)
        ConfigStore.shared.setCustomIcon(deviceID, iconKey: nil)
        dismiss(code: .OK)
    }

    @objc private func handleCancel() {
        dismiss(code: .cancel)
    }

    @objc private func handleSave() {
        ConfigStore.shared.setAlias(deviceID, alias: aliasField.stringValue)
        let inferredKey = DeviceIconResolver.infer(name: originalName, category: category).key
        ConfigStore.shared.setCustomIcon(deviceID, iconKey: selectedIconKey == inferredKey ? nil : selectedIconKey)
        dismiss(code: .OK)
    }

    private func dismiss(code: NSApplication.ModalResponse) {
        guard let win = window else { return }
        win.sheetParent?.endSheet(win, returnCode: code)
    }
}

// MARK: - Tab 1: Devices & Priority

private enum DeviceRowEntry {
    case device(SettingsDeviceItem)
    case sectionHeader(String)
}

private struct SettingsDeviceItem {
    let id: String
    let name: String
    let displayName: String
    let category: DeviceCategory
    let statusText: String
    let statusColor: NSColor
    let isOnline: Bool
    let isHidden: Bool
    let isPairedOnly: Bool
    let btAddress: String?
    let btIsConnecting: Bool
    let btIsConnected: Bool
    let subtitle: String
    let rankIndex: Int?
}

private final class DevicesSettingsViewController: NSViewController, NSTableViewDataSource, NSTableViewDelegate {
    private let monitor: AudioMonitor
    private var tableView: NSTableView!
    private var countLabel: NSTextField!
    private var renameBtn: NSButton!
    private var unhideAllBtn: NSButton!
    private var editSheet: DeviceEditSheetController?
    private var rows: [DeviceRowEntry] = []

    init(monitor: AudioMonitor) {
        self.monitor = monitor
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadView() {
        let root = NSView()
        self.view = root

        let header = makeSettingsHeader(
            title: "设备与优先级",
            subtitle: "拖拽行调整自动切换顺序（越靠上越优先）；双击设备可修改别名和图标。"
        )

        countLabel = NSTextField(labelWithString: "")
        countLabel.translatesAutoresizingMaskIntoConstraints = false
        countLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        countLabel.textColor = .secondaryLabelColor

        let card = Theme.makeGlassCard(style: .regular, cornerRadius: 16)
        let cardContent = NSView()
        Theme.embed(cardContent, in: card)

        tableView = NSTableView()
        tableView.headerView = nil
        tableView.usesAlternatingRowBackgroundColors = false
        tableView.backgroundColor = .clear
        tableView.intercellSpacing = NSSize(width: 0, height: 0)
        tableView.selectionHighlightStyle = .regular
        tableView.dataSource = self
        tableView.delegate = self
        tableView.doubleAction = #selector(handleRenameSelected)
        tableView.target = self
        tableView.registerForDraggedTypes([dragEndpointPasteboardType])
        tableView.draggingDestinationFeedbackStyle = .gap

        let colMain = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("main"))
        colMain.resizingMask = .autoresizingMask
        tableView.addTableColumn(colMain)
        tableView.columnAutoresizingStyle = .uniformColumnAutoresizingStyle

        let scroll = NSScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.documentView = tableView
        cardContent.addSubview(scroll)

        renameBtn = Theme.makeCapsuleGlassButton(title: "重命名 / 换图标…", target: self, action: #selector(handleRenameSelected))
        renameBtn.isEnabled = false
        unhideAllBtn = Theme.makeCapsuleGlassButton(title: "恢复隐藏设备", target: self, action: #selector(handleUnhideAll))
        let resetBtn = Theme.makeCapsuleGlassButton(title: "按默认类型重置排序", target: self, action: #selector(handleResetOrder))

        root.addSubview(header)
        root.addSubview(countLabel)
        root.addSubview(card)
        root.addSubview(renameBtn)
        root.addSubview(unhideAllBtn)
        root.addSubview(resetBtn)

        NSLayoutConstraint.activate([
            header.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 22),
            header.topAnchor.constraint(equalTo: root.topAnchor, constant: 14),
            header.trailingAnchor.constraint(lessThanOrEqualTo: countLabel.leadingAnchor, constant: -12),

            countLabel.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -24),
            countLabel.topAnchor.constraint(equalTo: root.topAnchor, constant: 18),

            card.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 20),
            card.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -20),
            card.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 12),
            card.bottomAnchor.constraint(equalTo: renameBtn.topAnchor, constant: -14),

            scroll.leadingAnchor.constraint(equalTo: cardContent.leadingAnchor, constant: 6),
            scroll.trailingAnchor.constraint(equalTo: cardContent.trailingAnchor, constant: -6),
            scroll.topAnchor.constraint(equalTo: cardContent.topAnchor, constant: 6),
            scroll.bottomAnchor.constraint(equalTo: cardContent.bottomAnchor, constant: -6),

            renameBtn.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 20),
            renameBtn.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -18),

            unhideAllBtn.leadingAnchor.constraint(equalTo: renameBtn.trailingAnchor, constant: 8),
            unhideAllBtn.centerYAnchor.constraint(equalTo: renameBtn.centerYAnchor),

            resetBtn.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -20),
            resetBtn.centerYAnchor.constraint(equalTo: renameBtn.centerYAnchor)
        ])

        NotificationCenter.default.addObserver(self, selector: #selector(reload), name: .audioSnapshotDidChange, object: monitor)
        NotificationCenter.default.addObserver(self, selector: #selector(reload), name: .configDidChange, object: ConfigStore.shared)
        NotificationCenter.default.addObserver(self, selector: #selector(reload), name: .pairedBluetoothDidChange, object: BluetoothAudioManager.shared)
        reload()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    @objc func reload() {
        let cfg = ConfigStore.shared.config
        let onlineEndpoints = monitor.snapshot.endpoints
        let offlineBT = BluetoothAudioManager.shared.offlinePairedDevices(excluding: onlineEndpoints)

        var built: [DeviceRowEntry] = []
        var seenIDs = Set<String>()
        var orderedIDs = cfg.priorityOrder
        for ep in onlineEndpoints where !orderedIDs.contains(ep.id) {
            orderedIDs.append(ep.id)
        }
        for id in cfg.knownDevices.keys where !orderedIDs.contains(id) {
            orderedIDs.append(id)
        }

        for (rank, id) in orderedIDs.enumerated() {
            seenIDs.insert(id)
            let online = onlineEndpoints.first(where: { $0.id == id })
            let cat = online?.category ?? cfg.knownDevices[id]?.category ?? .other
            let rawName = online?.effectiveName ?? cfg.knownDevices[id]?.lastKnownName ?? id
            let disp = ConfigStore.shared.displayName(for: id, fallback: rawName)
            let isHidden = cfg.hiddenEndpointIDs.contains(id)
            let (statusText, statusColor): (String, NSColor) = {
                if let online {
                    return online.isDefault ? ("当前", .systemBlue) : ("在线", .systemGreen)
                }
                return ("离线", .secondaryLabelColor)
            }()
            let iconOpt = DeviceIconResolver.resolve(id: id, name: rawName, category: cat)
            let sub = online?.transportDescription ?? (cat == .bluetoothSpeaker && iconOpt.key == "soundbar" ? "条形音箱" : cat.displayName)
            built.append(.device(SettingsDeviceItem(
                id: id,
                name: rawName,
                displayName: disp,
                category: cat,
                statusText: statusText,
                statusColor: statusColor,
                isOnline: online != nil,
                isHidden: isHidden,
                isPairedOnly: false,
                btAddress: nil,
                btIsConnecting: false,
                btIsConnected: false,
                subtitle: sub,
                rankIndex: rank
            )))
        }

        let pairedItems = offlineBT.filter { !seenIDs.contains("bt:\($0.normalizedAddress)") }
        if !pairedItems.isEmpty {
            built.append(.sectionHeader("已配对蓝牙音频 · 可直接连接或自定义外观"))
            for bt in pairedItems {
                let btID = "bt:\(bt.normalizedAddress)"
                let disp = ConfigStore.shared.displayName(for: btID, fallback: bt.name)
                let iconOpt = DeviceIconResolver.resolve(id: btID, name: bt.name, category: bt.category)
                let typeLabel = iconOpt.key == "soundbar" ? "条形音箱" : bt.category.displayName
                built.append(.device(SettingsDeviceItem(
                    id: btID,
                    name: bt.name,
                    displayName: disp,
                    category: bt.category,
                    statusText: bt.isConnected ? "未启用麦" : "已配对",
                    statusColor: bt.isConnected ? .systemOrange : .systemIndigo,
                    isOnline: false,
                    isHidden: false,
                    isPairedOnly: true,
                    btAddress: bt.address,
                    btIsConnecting: bt.isConnecting,
                    btIsConnected: bt.isConnected,
                    subtitle: "\(typeLabel) · 蓝牙",
                    rankIndex: nil
                )))
            }
        }

        rows = built
        let totalDevices = built.reduce(0) { if case .device = $1 { return $0 + 1 } else { return $0 } }
        countLabel?.stringValue = "\(onlineEndpoints.count) 台在线 · 共 \(totalDevices) 台"
        unhideAllBtn?.isHidden = cfg.hiddenEndpointIDs.isEmpty
        tableView?.reloadData()
        updateRenameButtonState()
    }

    private func updateRenameButtonState() {
        let row = tableView?.selectedRow ?? -1
        if row >= 0, row < rows.count, case .device = rows[row] {
            renameBtn?.isEnabled = true
        } else {
            renameBtn?.isEnabled = false
        }
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        rows.count
    }

    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        guard row < rows.count else { return 54 }
        if case .sectionHeader = rows[row] { return 30 }
        return 54
    }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
        guard row < rows.count else { return false }
        if case .sectionHeader = rows[row] { return false }
        return true
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        updateRenameButtonState()
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard row < rows.count else { return nil }

        switch rows[row] {
        case .sectionHeader(let text):
            let header = NSView()
            let topLine = makeHairlineDivider()
            topLine.alphaValue = 0.8
            let lbl = NSTextField(labelWithString: text)
            lbl.translatesAutoresizingMaskIntoConstraints = false
            lbl.font = .systemFont(ofSize: 10.5, weight: .semibold)
            lbl.textColor = .tertiaryLabelColor
            header.addSubview(topLine)
            header.addSubview(lbl)
            NSLayoutConstraint.activate([
                topLine.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: 12),
                topLine.trailingAnchor.constraint(equalTo: header.trailingAnchor, constant: -12),
                topLine.topAnchor.constraint(equalTo: header.topAnchor, constant: 4),
                lbl.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: 14),
                lbl.bottomAnchor.constraint(equalTo: header.bottomAnchor, constant: -4)
            ])
            return header

        case .device(let item):
            let cell = NSView()
            let grip = NSImageView()
            grip.translatesAutoresizingMaskIntoConstraints = false
            grip.image = NSImage(named: "IconDrag")
            grip.contentTintColor = .tertiaryLabelColor
            grip.isHidden = item.isPairedOnly

            let rankPill = Theme.makeBadgePill(
                text: item.rankIndex.map { "#\($0 + 1)" } ?? "BT",
                textColor: item.isPairedOnly ? .systemIndigo : .secondaryLabelColor,
                bgColor: NSColor.labelColor.withAlphaComponent(0.07)
            )

            let iconAsset = DeviceIconResolver.assetName(id: item.id, name: item.name, category: item.category)
            let badge = Theme.makeDeviceBadge(for: item.category, assetName: iconAsset, size: 34, iconSize: 22)

            let nameLbl = NSTextField(labelWithString: item.displayName)
            nameLbl.translatesAutoresizingMaskIntoConstraints = false
            nameLbl.font = .systemFont(ofSize: 12.5, weight: .medium)
            nameLbl.textColor = item.isHidden ? .tertiaryLabelColor : .labelColor
            nameLbl.lineBreakMode = .byTruncatingTail

            let subLbl = NSTextField(labelWithString: item.subtitle)
            subLbl.translatesAutoresizingMaskIntoConstraints = false
            subLbl.font = .systemFont(ofSize: 10.5)
            subLbl.textColor = .secondaryLabelColor
            subLbl.lineBreakMode = .byTruncatingTail

            let textStack = NSStackView(views: [nameLbl, subLbl])
            textStack.translatesAutoresizingMaskIntoConstraints = false
            textStack.orientation = .vertical
            textStack.alignment = .leading
            textStack.spacing = 1.5

            let statusPill = Theme.makeBadgePill(
                text: item.statusText,
                textColor: item.statusColor,
                bgColor: item.statusColor.withAlphaComponent(0.16)
            )

            // Sortable CoreAudio rows get a Show/Hide NSSwitch; paired offline BT rows get a real Connect/Disconnect button!
            let trailingControl: NSView
            if item.isPairedOnly, let addr = item.btAddress {
                let btnTitle = item.btIsConnecting ? "连接中…" : (item.btIsConnected ? "断开" : "连接")
                let btBtn = Theme.makeCapsuleGlassButton(
                    title: btnTitle,
                    minWidth: 54,
                    target: self,
                    action: item.btIsConnected ? #selector(handleDisconnectBT(_:)) : #selector(handleConnectBT(_:))
                )
                btBtn.isEnabled = !item.btIsConnecting
                btBtn.identifier = NSUserInterfaceItemIdentifier(addr)
                trailingControl = btBtn
            } else {
                let visSwitch = NSSwitch()
                visSwitch.translatesAutoresizingMaskIntoConstraints = false
                visSwitch.controlSize = .small
                visSwitch.state = item.isHidden ? .off : .on
                visSwitch.tag = row
                visSwitch.toolTip = item.isHidden ? "在菜单栏中隐藏" : "在菜单栏中显示"
                visSwitch.target = self
                visSwitch.action = #selector(handleToggleHidden(_:))
                trailingControl = visSwitch
            }

            cell.addSubview(grip)
            cell.addSubview(rankPill)
            cell.addSubview(badge)
            cell.addSubview(textStack)
            cell.addSubview(statusPill)
            cell.addSubview(trailingControl)

            NSLayoutConstraint.activate([
                grip.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 12),
                grip.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
                grip.widthAnchor.constraint(equalToConstant: 14),
                grip.heightAnchor.constraint(equalToConstant: 14),

                rankPill.leadingAnchor.constraint(equalTo: grip.trailingAnchor, constant: 6),
                rankPill.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
                rankPill.widthAnchor.constraint(greaterThanOrEqualToConstant: 30),

                badge.leadingAnchor.constraint(equalTo: rankPill.trailingAnchor, constant: 10),
                badge.centerYAnchor.constraint(equalTo: cell.centerYAnchor),

                textStack.leadingAnchor.constraint(equalTo: badge.trailingAnchor, constant: 11),
                textStack.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
                textStack.trailingAnchor.constraint(lessThanOrEqualTo: statusPill.leadingAnchor, constant: -10),

                statusPill.trailingAnchor.constraint(equalTo: trailingControl.leadingAnchor, constant: -12),
                statusPill.centerYAnchor.constraint(equalTo: cell.centerYAnchor),

                trailingControl.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -14),
                trailingControl.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
            ])

            // Clean hairline divider except before section header or at very bottom
            let nextIsDevice: Bool = {
                guard row + 1 < rows.count else { return false }
                if case .device = rows[row + 1] { return true }
                return false
            }()
            if nextIsDevice {
                let divider = makeHairlineDivider()
                cell.addSubview(divider)
                NSLayoutConstraint.activate([
                    divider.leadingAnchor.constraint(equalTo: textStack.leadingAnchor),
                    divider.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -14),
                    divider.bottomAnchor.constraint(equalTo: cell.bottomAnchor)
                ])
            }

            return cell
        }
    }

    // Drag & Drop Reordering (CoreAudio endpoints only)
    func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int) -> NSPasteboardWriting? {
        guard row < rows.count, case .device(let item) = rows[row], !item.isPairedOnly else { return nil }
        let p = NSPasteboardItem()
        p.setString(item.id, forType: dragEndpointPasteboardType)
        return p
    }

    func tableView(_ tableView: NSTableView, validateDrop info: NSDraggingInfo, proposedRow row: Int, proposedDropOperation dropOperation: NSTableView.DropOperation) -> NSDragOperation {
        let sortableCount = rows.reduce(0) { acc, entry in
            if case .device(let item) = entry, !item.isPairedOnly { return acc + 1 }
            return acc
        }
        return (dropOperation == .above && row <= sortableCount) ? .move : []
    }

    func tableView(_ tableView: NSTableView, acceptDrop info: NSDraggingInfo, row: Int, dropOperation: NSTableView.DropOperation) -> Bool {
        guard let draggedID = info.draggingPasteboard.string(forType: dragEndpointPasteboardType) else {
            return false
        }
        var order: [String] = rows.compactMap { entry in
            if case .device(let item) = entry, !item.isPairedOnly { return item.id }
            return nil
        }
        guard let oldIndex = order.firstIndex(of: draggedID) else { return false }
        order.remove(at: oldIndex)
        let targetIndex = oldIndex < row ? max(0, row - 1) : row
        order.insert(draggedID, at: min(targetIndex, order.count))
        ConfigStore.shared.setPriorityOrder(order)
        return true
    }

    @objc private func handleToggleHidden(_ sender: NSSwitch) {
        let row = sender.tag
        guard row < rows.count, case .device(let item) = rows[row] else { return }
        ConfigStore.shared.setHidden(item.id, hidden: sender.state == .off)
    }

    @objc private func handleConnectBT(_ sender: NSButton) {
        guard let addr = sender.identifier?.rawValue else { return }
        BluetoothAudioManager.shared.connect(address: addr) { [weak self] _ in
            self?.monitor.refreshNow()
        }
    }

    @objc private func handleDisconnectBT(_ sender: NSButton) {
        guard let addr = sender.identifier?.rawValue else { return }
        BluetoothAudioManager.shared.disconnect(address: addr) { [weak self] _ in
            self?.monitor.refreshNow()
        }
    }

    @objc private func handleUnhideAll() {
        ConfigStore.shared.unhideAll()
    }

    @objc private func handleRenameSelected() {
        let row = tableView.selectedRow
        guard row >= 0, row < rows.count, case .device(let item) = rows[row], let parentWindow = view.window else { return }
        let sheet = DeviceEditSheetController(deviceID: item.id, originalName: item.name, category: item.category)
        editSheet = sheet
        guard let sheetWin = sheet.window else { return }
        parentWindow.beginSheet(sheetWin) { [weak self] _ in
            self?.editSheet = nil
            self?.reload()
        }
    }

    @objc private func handleResetOrder() {
        let sortable: [SettingsDeviceItem] = rows.compactMap { entry in
            if case .device(let item) = entry, !item.isPairedOnly { return item }
            return nil
        }
        let sorted = sortable.sorted { lhs, rhs in
            if lhs.category.defaultPriorityRank != rhs.category.defaultPriorityRank {
                return lhs.category.defaultPriorityRank < rhs.category.defaultPriorityRank
            }
            return lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName) == .orderedAscending
        }
        ConfigStore.shared.setPriorityOrder(sorted.map(\.id))
    }
}

// MARK: - Tab 2: App Rules

private final class RulesSettingsViewController: NSViewController, NSTableViewDataSource, NSTableViewDelegate {
    private let monitor: AudioMonitor
    private let engine: SwitchingEngine
    private var tableView: NSTableView!
    private var scrollView: NSScrollView!
    private var emptyView: NSView!
    private var modeBannerLabel: NSTextField!
    private var switchModeBtn: NSButton!
    private var rules: [AppMicRule] = []

    init(monitor: AudioMonitor, engine: SwitchingEngine) {
        self.monitor = monitor
        self.engine = engine
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadView() {
        let root = NSView()
        self.view = root

        let header = makeSettingsHeader(
            title: "App 规则",
            subtitle: "在「按 App」模式下，命中应用开始用麦时自动切换到指定设备，结束后回退到优先级列表。"
        )

        let modeBanner = Theme.makeGlassCard(style: .clear, cornerRadius: 12)
        let bannerContent = NSView()
        Theme.embed(bannerContent, in: modeBanner)

        modeBannerLabel = NSTextField(labelWithString: "")
        modeBannerLabel.translatesAutoresizingMaskIntoConstraints = false
        modeBannerLabel.font = .systemFont(ofSize: 12, weight: .medium)
        modeBannerLabel.textColor = .labelColor

        switchModeBtn = Theme.makeCapsuleGlassButton(title: "切换为按 App 模式", tintColor: .systemBlue, target: self, action: #selector(handleSwitchToPerApp))

        bannerContent.addSubview(modeBannerLabel)
        bannerContent.addSubview(switchModeBtn)
        NSLayoutConstraint.activate([
            modeBanner.heightAnchor.constraint(equalToConstant: 42),
            modeBannerLabel.leadingAnchor.constraint(equalTo: bannerContent.leadingAnchor, constant: 14),
            modeBannerLabel.centerYAnchor.constraint(equalTo: bannerContent.centerYAnchor),
            switchModeBtn.trailingAnchor.constraint(equalTo: bannerContent.trailingAnchor, constant: -12),
            switchModeBtn.centerYAnchor.constraint(equalTo: bannerContent.centerYAnchor)
        ])

        let card = Theme.makeGlassCard(style: .regular, cornerRadius: 16)
        let cardContent = NSView()
        Theme.embed(cardContent, in: card)

        tableView = NSTableView()
        tableView.rowHeight = 52
        tableView.headerView = nil
        tableView.backgroundColor = .clear
        tableView.intercellSpacing = NSSize(width: 0, height: 0)
        tableView.dataSource = self
        tableView.delegate = self

        let colMain = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("rule"))
        colMain.resizingMask = .autoresizingMask
        tableView.addTableColumn(colMain)
        tableView.columnAutoresizingStyle = .uniformColumnAutoresizingStyle

        scrollView = NSScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.documentView = tableView

        emptyView = buildEmptyState()
        cardContent.addSubview(scrollView)
        cardContent.addSubview(emptyView)

        let addRunningBtn = Theme.makeCapsuleGlassButton(title: "添加运行中的应用…", target: self, action: #selector(handleAddFromRunning(_:)))
        let addFileBtn = Theme.makeCapsuleGlassButton(title: "选择 App 文件…", target: self, action: #selector(handlePickAppFile))

        root.addSubview(header)
        root.addSubview(modeBanner)
        root.addSubview(card)
        root.addSubview(addRunningBtn)
        root.addSubview(addFileBtn)

        NSLayoutConstraint.activate([
            header.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 22),
            header.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -22),
            header.topAnchor.constraint(equalTo: root.topAnchor, constant: 14),

            modeBanner.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 20),
            modeBanner.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -20),
            modeBanner.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 12),

            card.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 20),
            card.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -20),
            card.topAnchor.constraint(equalTo: modeBanner.bottomAnchor, constant: 12),
            card.bottomAnchor.constraint(equalTo: addRunningBtn.topAnchor, constant: -14),

            scrollView.leadingAnchor.constraint(equalTo: cardContent.leadingAnchor, constant: 6),
            scrollView.trailingAnchor.constraint(equalTo: cardContent.trailingAnchor, constant: -6),
            scrollView.topAnchor.constraint(equalTo: cardContent.topAnchor, constant: 6),
            scrollView.bottomAnchor.constraint(equalTo: cardContent.bottomAnchor, constant: -6),

            emptyView.centerXAnchor.constraint(equalTo: cardContent.centerXAnchor),
            emptyView.centerYAnchor.constraint(equalTo: cardContent.centerYAnchor),
            emptyView.widthAnchor.constraint(lessThanOrEqualTo: cardContent.widthAnchor, constant: -48),

            addRunningBtn.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 20),
            addRunningBtn.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -18),

            addFileBtn.leadingAnchor.constraint(equalTo: addRunningBtn.trailingAnchor, constant: 8),
            addFileBtn.centerYAnchor.constraint(equalTo: addRunningBtn.centerYAnchor)
        ])

        NotificationCenter.default.addObserver(self, selector: #selector(reload), name: .configDidChange, object: ConfigStore.shared)
        reload()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    private func buildEmptyState() -> NSView {
        let holder = NSView()
        holder.translatesAutoresizingMaskIntoConstraints = false

        let badge = Theme.makeDeviceBadge(for: .usbMic, assetName: "IconRules", size: 48, iconSize: 24)
        let title = NSTextField(labelWithString: "还没有 App 话筒规则")
        title.translatesAutoresizingMaskIntoConstraints = false
        title.font = .systemFont(ofSize: 14, weight: .semibold)
        title.alignment = .center

        let desc = NSTextField(wrappingLabelWithString: "比如让会议软件自动切到 Type-C 麦或 AirPods，平时听歌保持内置/外接麦不降音质。")
        desc.translatesAutoresizingMaskIntoConstraints = false
        desc.font = .systemFont(ofSize: 11.5)
        desc.textColor = .secondaryLabelColor
        desc.alignment = .center

        let stack = NSStackView(views: [badge, title, desc])
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 8
        holder.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: holder.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: holder.trailingAnchor),
            stack.topAnchor.constraint(equalTo: holder.topAnchor),
            stack.bottomAnchor.constraint(equalTo: holder.bottomAnchor),
            desc.widthAnchor.constraint(equalToConstant: 320)
        ])
        return holder
    }

    @objc func reload() {
        let cfg = ConfigStore.shared.config
        rules = cfg.appRules
        let isPerApp = (cfg.switchingMode == .perApp)
        modeBannerLabel?.stringValue = isPerApp ? "当前已启用「按 App」模式，规则会实时生效" : "当前为「优先级」模式，规则暂不触发"
        modeBannerLabel?.textColor = isPerApp ? .systemGreen : .secondaryLabelColor
        switchModeBtn?.isHidden = isPerApp

        emptyView?.isHidden = !rules.isEmpty
        scrollView?.isHidden = rules.isEmpty
        tableView?.reloadData()
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        rules.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard row < rules.count else { return nil }
        let rule = rules[row]

        let cell = NSView()
        let sw = NSSwitch()
        sw.translatesAutoresizingMaskIntoConstraints = false
        sw.controlSize = .small
        sw.state = rule.isEnabled ? .on : .off
        sw.tag = row
        sw.target = self
        sw.action = #selector(handleToggleRule(_:))

        let iv = NSImageView()
        iv.translatesAutoresizingMaskIntoConstraints = false
        if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: rule.bundleID) {
            iv.image = NSWorkspace.shared.icon(forFile: appURL.path)
        } else {
            iv.image = NSImage(named: "RealStudioMic")
        }

        let nameLbl = NSTextField(labelWithString: rule.appName)
        nameLbl.translatesAutoresizingMaskIntoConstraints = false
        nameLbl.font = .systemFont(ofSize: 12.5, weight: .medium)
        nameLbl.lineBreakMode = .byTruncatingTail

        let bundleLbl = NSTextField(labelWithString: rule.bundleID)
        bundleLbl.translatesAutoresizingMaskIntoConstraints = false
        bundleLbl.font = .systemFont(ofSize: 10)
        bundleLbl.textColor = .tertiaryLabelColor
        bundleLbl.lineBreakMode = .byTruncatingTail

        let textStack = NSStackView(views: [nameLbl, bundleLbl])
        textStack.translatesAutoresizingMaskIntoConstraints = false
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = 1

        let popup = NSPopUpButton(frame: .zero, pullsDown: false)
        popup.translatesAutoresizingMaskIntoConstraints = false
        popup.tag = row
        popup.target = self
        popup.action = #selector(handleTargetChanged(_:))

        let knownIDs = ConfigStore.shared.config.priorityOrder
        for id in knownIDs {
            popup.addItem(withTitle: ConfigStore.shared.displayName(for: id))
            popup.lastItem?.representedObject = id
        }
        if !knownIDs.contains(rule.targetEndpointID) {
            popup.addItem(withTitle: rule.targetDisplayName)
            popup.lastItem?.representedObject = rule.targetEndpointID
        }
        if let idx = popup.itemArray.firstIndex(where: { ($0.representedObject as? String) == rule.targetEndpointID }) {
            popup.selectItem(at: idx)
        }

        let delBtn = Theme.makeGlassButton(imageName: "IconTrash", tooltip: "删除规则", diameter: 26, target: self, action: #selector(handleDeleteRule(_:)))
        delBtn.tag = row

        cell.addSubview(sw)
        cell.addSubview(iv)
        cell.addSubview(textStack)
        cell.addSubview(popup)
        cell.addSubview(delBtn)

        NSLayoutConstraint.activate([
            sw.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 12),
            sw.centerYAnchor.constraint(equalTo: cell.centerYAnchor),

            iv.leadingAnchor.constraint(equalTo: sw.trailingAnchor, constant: 12),
            iv.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            iv.widthAnchor.constraint(equalToConstant: 26),
            iv.heightAnchor.constraint(equalToConstant: 26),

            textStack.leadingAnchor.constraint(equalTo: iv.trailingAnchor, constant: 10),
            textStack.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            textStack.trailingAnchor.constraint(lessThanOrEqualTo: popup.leadingAnchor, constant: -12),

            popup.trailingAnchor.constraint(equalTo: delBtn.leadingAnchor, constant: -10),
            popup.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            popup.widthAnchor.constraint(equalToConstant: 210),

            delBtn.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -12),
            delBtn.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
        ])

        if row < rules.count - 1 {
            let divider = makeHairlineDivider()
            cell.addSubview(divider)
            NSLayoutConstraint.activate([
                divider.leadingAnchor.constraint(equalTo: textStack.leadingAnchor),
                divider.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -12),
                divider.bottomAnchor.constraint(equalTo: cell.bottomAnchor)
            ])
        }

        return cell
    }

    @objc private func handleSwitchToPerApp() {
        engine.setMode(.perApp)
    }

    @objc private func handleToggleRule(_ sender: NSSwitch) {
        let row = sender.tag
        guard row < rules.count else { return }
        var rule = rules[row]
        rule.isEnabled = (sender.state == .on)
        ConfigStore.shared.upsertRule(rule)
    }

    @objc private func handleTargetChanged(_ sender: NSPopUpButton) {
        let row = sender.tag
        guard row < rules.count,
              let targetID = sender.selectedItem?.representedObject as? String else { return }
        var rule = rules[row]
        rule.targetEndpointID = targetID
        rule.targetDisplayName = ConfigStore.shared.displayName(for: targetID)
        ConfigStore.shared.upsertRule(rule)
    }

    @objc private func handleDeleteRule(_ sender: NSButton) {
        let row = sender.tag
        guard row < rules.count else { return }
        ConfigStore.shared.removeRule(id: rules[row].id)
    }

    @objc private func handleAddFromRunning(_ sender: NSButton) {
        let menu = NSMenu()
        let apps = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.bundleIdentifier != nil }
            .sorted { ($0.localizedName ?? "").localizedCaseInsensitiveCompare($1.localizedName ?? "") == .orderedAscending }

        for app in apps {
            guard let bundleID = app.bundleIdentifier, let name = app.localizedName else { continue }
            let item = NSMenuItem(title: name, action: #selector(handlePickedRunningApp(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = [bundleID, name]
            item.image = app.icon
            item.image?.size = NSSize(width: 16, height: 16)
            menu.addItem(item)
        }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height + 4), in: sender)
    }

    @objc private func handlePickedRunningApp(_ sender: NSMenuItem) {
        guard let pair = sender.representedObject as? [String], pair.count == 2 else { return }
        addRule(bundleID: pair[0], appName: pair[1])
    }

    @objc private func handlePickAppFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url, let bundle = Bundle(url: url),
           let bundleID = bundle.bundleIdentifier {
            let name = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
                ?? url.deletingPathExtension().lastPathComponent
            addRule(bundleID: bundleID, appName: name)
        }
    }

    private func addRule(bundleID: String, appName: String) {
        guard let defaultEp = monitor.snapshot.defaultEndpoint ?? monitor.snapshot.endpoints.first else { return }
        let rule = AppMicRule(
            bundleID: bundleID,
            appName: appName,
            targetEndpointID: defaultEp.id,
            targetDisplayName: ConfigStore.shared.displayName(for: defaultEp),
            isEnabled: true
        )
        ConfigStore.shared.upsertRule(rule)
    }
}

// MARK: - Tab 3: General & Logs

private final class GeneralSettingsViewController: NSViewController, NSTableViewDataSource, NSTableViewDelegate {
    private var launchSwitch: NSSwitch!
    private var blockBTSwitch: NSSwitch!
    private var autoPlugSwitch: NSSwitch!
    private var unlockDisconnectSwitch: NSSwitch!
    private var debouncePopup: NSPopUpButton!
    private var cooldownPopup: NSPopUpButton!
    private var logTable: NSTableView!
    private var logScroll: NSScrollView!
    private var logEmptyLabel: NSTextField!
    private var clearBtn: NSButton!
    private var logs: [SwitchLogEntry] = []

    private let fmt: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "MM-dd HH:mm:ss"
        return df
    }()

    override func loadView() {
        let root = NSView()
        self.view = root

        let optionsCard = Theme.makeGlassCard(style: .regular, cornerRadius: 16)
        let optContent = NSView()
        Theme.embed(optContent, in: optionsCard)

        launchSwitch = makeSwitch(action: #selector(handleLaunchToggle(_:)))
        blockBTSwitch = makeSwitch(action: #selector(handleOptionToggle))
        autoPlugSwitch = makeSwitch(action: #selector(handleOptionToggle))
        unlockDisconnectSwitch = makeSwitch(action: #selector(handleOptionToggle))

        debouncePopup = NSPopUpButton()
        debouncePopup.translatesAutoresizingMaskIntoConstraints = false
        for ms in [200, 350, 500, 800] {
            debouncePopup.addItem(withTitle: "\(ms) ms")
            debouncePopup.lastItem?.tag = ms
        }
        debouncePopup.target = self
        debouncePopup.action = #selector(handleTimingChange)

        cooldownPopup = NSPopUpButton()
        cooldownPopup.translatesAutoresizingMaskIntoConstraints = false
        for ms in [1000, 1500, 2500, 3500] {
            cooldownPopup.addItem(withTitle: String(format: "%.1f 秒", Double(ms) / 1000.0))
            cooldownPopup.lastItem?.tag = ms
        }
        cooldownPopup.target = self
        cooldownPopup.action = #selector(handleTimingChange)

        let timingControls = NSStackView()
        timingControls.translatesAutoresizingMaskIntoConstraints = false
        timingControls.orientation = .horizontal
        timingControls.alignment = .centerY
        timingControls.spacing = 10
        let dLbl = NSTextField(labelWithString: "防抖")
        dLbl.font = .systemFont(ofSize: 11.5)
        dLbl.textColor = .secondaryLabelColor
        let cLbl = NSTextField(labelWithString: "冷却")
        cLbl.font = .systemFont(ofSize: 11.5)
        cLbl.textColor = .secondaryLabelColor
        timingControls.addArrangedSubview(dLbl)
        timingControls.addArrangedSubview(debouncePopup)
        timingControls.addArrangedSubview(cLbl)
        timingControls.addArrangedSubview(cooldownPopup)

        let formRows: [NSView] = [
            makeFormRow(title: "开机自动启动", subtitle: "登录 macOS 后自动驻留菜单栏", trailing: launchSwitch),
            makeFormRow(title: "防止蓝牙设备抢麦", subtitle: "拦截 AirPods、蓝牙耳机、条形音箱连接时抢走默认话筒", trailing: blockBTSwitch),
            makeFormRow(title: "插入高优先级设备时自动切换", subtitle: "Type-C / USB 或 3.5mm 外接话筒接入时立即切换", trailing: autoPlugSwitch),
            makeFormRow(title: "锁定设备断开时自动恢复", subtitle: "手动锁定的设备离线后恢复自动切换策略", trailing: unlockDisconnectSwitch),
            makeFormRow(title: "切换节奏", subtitle: "防抖与防抢占冷却时间（蓝牙握手较慢时可适当调高）", trailing: timingControls)
        ]

        let optStack = NSStackView()
        optStack.translatesAutoresizingMaskIntoConstraints = false
        optStack.orientation = .vertical
        optStack.alignment = .leading
        optStack.spacing = 0
        optContent.addSubview(optStack)

        for (idx, r) in formRows.enumerated() {
            optStack.addArrangedSubview(r)
            r.widthAnchor.constraint(equalTo: optStack.widthAnchor).isActive = true
            if idx < formRows.count - 1 {
                let sep = makeHairlineDivider()
                let sepWrap = NSView()
                sepWrap.translatesAutoresizingMaskIntoConstraints = false
                sepWrap.addSubview(sep)
                NSLayoutConstraint.activate([
                    sepWrap.heightAnchor.constraint(equalToConstant: 1),
                    sep.leadingAnchor.constraint(equalTo: sepWrap.leadingAnchor, constant: 16),
                    sep.trailingAnchor.constraint(equalTo: sepWrap.trailingAnchor, constant: -16),
                    sep.centerYAnchor.constraint(equalTo: sepWrap.centerYAnchor)
                ])
                optStack.addArrangedSubview(sepWrap)
                sepWrap.widthAnchor.constraint(equalTo: optStack.widthAnchor).isActive = true
            }
        }

        let logHeader = Theme.makeSectionHeader("切换日志（最近 50 条）")
        clearBtn = Theme.makeCapsuleGlassButton(title: "清空日志", target: self, action: #selector(handleClearLogs))

        let logCard = Theme.makeGlassCard(style: .regular, cornerRadius: 16)
        let logContent = NSView()
        Theme.embed(logContent, in: logCard)

        logTable = NSTableView()
        logTable.rowHeight = 32
        logTable.headerView = nil
        logTable.backgroundColor = .clear
        logTable.intercellSpacing = NSSize(width: 0, height: 0)
        logTable.dataSource = self
        logTable.delegate = self

        let cLog = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("log"))
        cLog.resizingMask = .autoresizingMask
        logTable.addTableColumn(cLog)
        logTable.columnAutoresizingStyle = .uniformColumnAutoresizingStyle

        logScroll = NSScrollView()
        logScroll.translatesAutoresizingMaskIntoConstraints = false
        logScroll.drawsBackground = false
        logScroll.borderType = .noBorder
        logScroll.hasVerticalScroller = true
        logScroll.autohidesScrollers = true
        logScroll.documentView = logTable

        logEmptyLabel = NSTextField(labelWithString: "暂无切换记录 · 发生自动或手动切换后将记录在这里")
        logEmptyLabel.translatesAutoresizingMaskIntoConstraints = false
        logEmptyLabel.font = .systemFont(ofSize: 12)
        logEmptyLabel.textColor = .tertiaryLabelColor

        logContent.addSubview(logScroll)
        logContent.addSubview(logEmptyLabel)

        root.addSubview(optionsCard)
        root.addSubview(logHeader)
        root.addSubview(clearBtn)
        root.addSubview(logCard)

        NSLayoutConstraint.activate([
            optionsCard.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 20),
            optionsCard.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -20),
            optionsCard.topAnchor.constraint(equalTo: root.topAnchor, constant: 14),

            optStack.leadingAnchor.constraint(equalTo: optContent.leadingAnchor),
            optStack.trailingAnchor.constraint(equalTo: optContent.trailingAnchor),
            optStack.topAnchor.constraint(equalTo: optContent.topAnchor, constant: 4),
            optStack.bottomAnchor.constraint(equalTo: optContent.bottomAnchor, constant: -4),

            logHeader.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 24),
            logHeader.topAnchor.constraint(equalTo: optionsCard.bottomAnchor, constant: 16),

            clearBtn.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -22),
            clearBtn.centerYAnchor.constraint(equalTo: logHeader.centerYAnchor),

            logCard.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 20),
            logCard.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -20),
            logCard.topAnchor.constraint(equalTo: logHeader.bottomAnchor, constant: 8),
            logCard.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -18),

            logScroll.leadingAnchor.constraint(equalTo: logContent.leadingAnchor, constant: 6),
            logScroll.trailingAnchor.constraint(equalTo: logContent.trailingAnchor, constant: -6),
            logScroll.topAnchor.constraint(equalTo: logContent.topAnchor, constant: 6),
            logScroll.bottomAnchor.constraint(equalTo: logContent.bottomAnchor, constant: -6),

            logEmptyLabel.centerXAnchor.constraint(equalTo: logContent.centerXAnchor),
            logEmptyLabel.centerYAnchor.constraint(equalTo: logContent.centerYAnchor)
        ])

        NotificationCenter.default.addObserver(self, selector: #selector(reload), name: .configDidChange, object: ConfigStore.shared)
        reload()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    private func makeSwitch(action: Selector) -> NSSwitch {
        let sw = NSSwitch()
        sw.translatesAutoresizingMaskIntoConstraints = false
        sw.controlSize = .small
        sw.target = self
        sw.action = action
        return sw
    }

    private func makeFormRow(title: String, subtitle: String, trailing: NSView) -> NSView {
        let row = NSView()
        row.translatesAutoresizingMaskIntoConstraints = false

        let tLbl = NSTextField(labelWithString: title)
        tLbl.translatesAutoresizingMaskIntoConstraints = false
        tLbl.font = .systemFont(ofSize: 13, weight: .medium)
        tLbl.textColor = .labelColor

        let sLbl = NSTextField(labelWithString: subtitle)
        sLbl.translatesAutoresizingMaskIntoConstraints = false
        sLbl.font = .systemFont(ofSize: 10.5)
        sLbl.textColor = .secondaryLabelColor
        sLbl.lineBreakMode = .byTruncatingTail

        let textStack = NSStackView(views: [tLbl, sLbl])
        textStack.translatesAutoresizingMaskIntoConstraints = false
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = 1.5

        trailing.setContentHuggingPriority(.required, for: .horizontal)
        trailing.setContentCompressionResistancePriority(.required, for: .horizontal)

        row.addSubview(textStack)
        row.addSubview(trailing)

        NSLayoutConstraint.activate([
            row.heightAnchor.constraint(equalToConstant: 48),
            textStack.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 16),
            textStack.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            textStack.trailingAnchor.constraint(lessThanOrEqualTo: trailing.leadingAnchor, constant: -16),

            trailing.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -16),
            trailing.centerYAnchor.constraint(equalTo: row.centerYAnchor)
        ])
        return row
    }

    @objc func reload() {
        let cfg = ConfigStore.shared.config
        launchSwitch?.state = (SMAppService.mainApp.status == .enabled) ? .on : .off
        blockBTSwitch?.state = cfg.blockBluetoothAutoHijack ? .on : .off
        autoPlugSwitch?.state = cfg.autoSwitchOnPlugIn ? .on : .off
        unlockDisconnectSwitch?.state = cfg.unlockWhenLockedDeviceDisconnects ? .on : .off

        if let idx = debouncePopup?.itemArray.firstIndex(where: { $0.tag == cfg.debounceMilliseconds }) {
            debouncePopup.selectItem(at: idx)
        }
        if let idx = cooldownPopup?.itemArray.firstIndex(where: { $0.tag == cfg.cooldownMilliseconds }) {
            cooldownPopup.selectItem(at: idx)
        }

        logs = cfg.switchLogs
        logEmptyLabel?.isHidden = !logs.isEmpty
        logScroll?.isHidden = logs.isEmpty
        clearBtn?.isEnabled = !logs.isEmpty
        logTable?.reloadData()
    }

    @objc private func handleLaunchToggle(_ sender: NSSwitch) {
        do {
            if sender.state == .on {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            sender.state = (SMAppService.mainApp.status == .enabled) ? .on : .off
            let alert = NSAlert()
            alert.messageText = "无法更改开机自启"
            alert.informativeText = "请先将 MicDock.app 放入 /Applications 目录后再开启自启。\n\(error.localizedDescription)"
            alert.runModal()
        }
    }

    @objc private func handleOptionToggle() {
        ConfigStore.shared.update { cfg in
            cfg.blockBluetoothAutoHijack = (blockBTSwitch.state == .on)
            cfg.autoSwitchOnPlugIn = (autoPlugSwitch.state == .on)
            cfg.unlockWhenLockedDeviceDisconnects = (unlockDisconnectSwitch.state == .on)
        }
    }

    @objc private func handleTimingChange() {
        let d = debouncePopup.selectedItem?.tag ?? 350
        let c = cooldownPopup.selectedItem?.tag ?? 1500
        ConfigStore.shared.update { cfg in
            cfg.debounceMilliseconds = d
            cfg.cooldownMilliseconds = c
        }
    }

    @objc private func handleClearLogs() {
        ConfigStore.shared.clearLogs()
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        logs.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard row < logs.count else { return nil }
        let entry = logs[row]

        let cell = NSView()
        let timeLbl = NSTextField(labelWithString: fmt.string(from: entry.timestamp))
        timeLbl.translatesAutoresizingMaskIntoConstraints = false
        timeLbl.font = .monospacedDigitSystemFont(ofSize: 10.5, weight: .regular)
        timeLbl.textColor = .tertiaryLabelColor

        let routeLbl = NSTextField(labelWithString: "\(entry.fromName) → \(entry.toName)")
        routeLbl.translatesAutoresizingMaskIntoConstraints = false
        routeLbl.font = .systemFont(ofSize: 11.5, weight: .medium)
        routeLbl.textColor = .labelColor
        routeLbl.lineBreakMode = .byTruncatingTail

        let reasonPill = Theme.makeBadgePill(
            text: entry.reason,
            textColor: .secondaryLabelColor,
            bgColor: NSColor.labelColor.withAlphaComponent(0.07)
        )

        cell.addSubview(timeLbl)
        cell.addSubview(routeLbl)
        cell.addSubview(reasonPill)

        NSLayoutConstraint.activate([
            timeLbl.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 12),
            timeLbl.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            timeLbl.widthAnchor.constraint(equalToConstant: 108),

            routeLbl.leadingAnchor.constraint(equalTo: timeLbl.trailingAnchor, constant: 8),
            routeLbl.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            routeLbl.trailingAnchor.constraint(lessThanOrEqualTo: reasonPill.leadingAnchor, constant: -10),

            reasonPill.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -12),
            reasonPill.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
        ])

        if row < logs.count - 1 {
            let divider = makeHairlineDivider()
            cell.addSubview(divider)
            NSLayoutConstraint.activate([
                divider.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 12),
                divider.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -12),
                divider.bottomAnchor.constraint(equalTo: cell.bottomAnchor)
            ])
        }

        return cell
    }
}
