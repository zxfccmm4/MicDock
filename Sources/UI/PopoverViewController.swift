import AppKit

final class DeviceRowView: NSView {
    let endpoint: InputEndpoint
    let displayName: String
    let priorityRank: Int
    let isLocked: Bool

    var onSelect: ((InputEndpoint) -> Void)?
    var onSelectAndLock: ((InputEndpoint) -> Void)?
    var onMoveToTop: ((InputEndpoint) -> Void)?
    var onRename: ((InputEndpoint) -> Void)?
    var onHide: ((InputEndpoint) -> Void)?
    var onDisconnectBluetooth: ((InputEndpoint) -> Void)?

    private var trackingArea: NSTrackingArea?
    private var isHovered = false {
        didSet { updateAppearance() }
    }

    init(endpoint: InputEndpoint, displayName: String, priorityRank: Int, isLocked: Bool) {
        self.endpoint = endpoint
        self.displayName = displayName
        self.priorityRank = priorityRank
        self.isLocked = isLocked
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.cornerRadius = Theme.rowCornerRadius
        layer?.cornerCurve = .continuous
        buildUI()
        updateAppearance()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func buildUI() {
        let badge = Theme.makeDeviceBadge(
            for: endpoint.category,
            assetName: DeviceIconResolver.assetName(for: endpoint),
            size: 32,
            iconSize: 17
        )

        let nameLabel = NSTextField(labelWithString: displayName)
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        nameLabel.font = .systemFont(ofSize: 12.5, weight: endpoint.isDefault ? .semibold : .medium)
        nameLabel.textColor = .labelColor
        nameLabel.lineBreakMode = .byTruncatingTail
        nameLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        var subtitleParts = [endpoint.transportDescription]
        if endpoint.isDefault && endpoint.category.isBluetooth {
            let modeText = endpoint.sampleRate > 0 && endpoint.sampleRate <= 24000
                ? "通话模式 \(Int(endpoint.sampleRate / 1000)) kHz"
                : "通话模式"
            subtitleParts.append(modeText)
        }
        let subtitleLabel = NSTextField(labelWithString: subtitleParts.joined(separator: " · "))
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        subtitleLabel.font = .systemFont(ofSize: 10.5, weight: .regular)
        subtitleLabel.textColor = .secondaryLabelColor
        subtitleLabel.lineBreakMode = .byTruncatingTail
        subtitleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let textStack = NSStackView(views: [nameLabel, subtitleLabel])
        textStack.translatesAutoresizingMaskIntoConstraints = false
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = 1.5

        let rankPill = Theme.makeBadgePill(
            text: "#\(priorityRank + 1)",
            textColor: endpoint.isDefault ? Theme.accentColor(for: endpoint.category) : .secondaryLabelColor,
            bgColor: NSColor.labelColor.withAlphaComponent(endpoint.isDefault ? 0.10 : 0.06)
        )

        // Fixed trailing indicator slot so #1 / #2 / #3 align into one clean vertical column
        let indicatorSlot = NSView()
        indicatorSlot.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            indicatorSlot.widthAnchor.constraint(equalToConstant: 18),
            indicatorSlot.heightAnchor.constraint(equalToConstant: 18)
        ])

        if endpoint.isDefault {
            let check = NSImageView()
            check.translatesAutoresizingMaskIntoConstraints = false
            check.image = NSImage(named: isLocked ? "IconLock" : "IconCheck")
            check.contentTintColor = isLocked ? .systemOrange : Theme.accentColor(for: endpoint.category)
            indicatorSlot.addSubview(check)
            NSLayoutConstraint.activate([
                check.centerXAnchor.constraint(equalTo: indicatorSlot.centerXAnchor),
                check.centerYAnchor.constraint(equalTo: indicatorSlot.centerYAnchor),
                check.widthAnchor.constraint(equalToConstant: isLocked ? 13 : 15),
                check.heightAnchor.constraint(equalToConstant: isLocked ? 13 : 15)
            ])
        }

        addSubview(badge)
        addSubview(textStack)
        addSubview(rankPill)
        addSubview(indicatorSlot)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 46),

            badge.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            badge.centerYAnchor.constraint(equalTo: centerYAnchor),

            textStack.leadingAnchor.constraint(equalTo: badge.trailingAnchor, constant: 10),
            textStack.centerYAnchor.constraint(equalTo: centerYAnchor),
            textStack.trailingAnchor.constraint(lessThanOrEqualTo: rankPill.leadingAnchor, constant: -8),

            rankPill.trailingAnchor.constraint(equalTo: indicatorSlot.leadingAnchor, constant: -6),
            rankPill.centerYAnchor.constraint(equalTo: centerYAnchor),

            indicatorSlot.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            indicatorSlot.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    private func updateAppearance() {
        let accent = Theme.accentColor(for: endpoint.category)
        if endpoint.isDefault {
            layer?.backgroundColor = accent.withAlphaComponent(isHovered ? 0.22 : 0.16).cgColor
            layer?.borderWidth = 0.6
            layer?.borderColor = accent.withAlphaComponent(0.32).cgColor
        } else if isHovered {
            layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.08).cgColor
            layer?.borderWidth = 0
        } else {
            layer?.backgroundColor = NSColor.clear.cgColor
            layer?.borderWidth = 0
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        trackingArea = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(trackingArea!)
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
    }

    override func mouseUp(with event: NSEvent) {
        let loc = convert(event.locationInWindow, from: nil)
        if bounds.contains(loc) {
            onSelect?(endpoint)
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        let menu = NSMenu()
        let lockItem = NSMenuItem(title: "设为当前并锁定", action: #selector(handleLock), keyEquivalent: "")
        lockItem.target = self
        menu.addItem(lockItem)

        let topItem = NSMenuItem(title: "置顶为最高优先级", action: #selector(handleTop), keyEquivalent: "")
        topItem.target = self
        menu.addItem(topItem)

        menu.addItem(.separator())

        let renameItem = NSMenuItem(title: "重命名…", action: #selector(handleRename), keyEquivalent: "")
        renameItem.target = self
        menu.addItem(renameItem)

        let hideItem = NSMenuItem(title: "隐藏此设备", action: #selector(handleHide), keyEquivalent: "")
        hideItem.target = self
        menu.addItem(hideItem)

        if endpoint.category.isBluetooth {
            menu.addItem(.separator())
            let disconnectItem = NSMenuItem(title: "断开蓝牙连接", action: #selector(handleDisconnectBT), keyEquivalent: "")
            disconnectItem.target = self
            menu.addItem(disconnectItem)
        }

        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }

    @objc private func handleLock() { onSelectAndLock?(endpoint) }
    @objc private func handleTop() { onMoveToTop?(endpoint) }
    @objc private func handleRename() { onRename?(endpoint) }
    @objc private func handleHide() { onHide?(endpoint) }
    @objc private func handleDisconnectBT() { onDisconnectBluetooth?(endpoint) }
}

final class PopoverViewController: NSViewController {
    private let monitor: AudioMonitor
    private let engine: SwitchingEngine
    private let meter: InputLevelMeter
    private let onOpenSettings: (String?) -> Void

    private var containerView: NSGlassEffectContainerView!
    private var rootStack: NSStackView!

    // Header controls
    private var heroBadgeContainer: NSView!
    private var heroNameLabel: NSTextField!
    private var heroSubtitleLabel: NSTextField!
    private var heroWarningPill: NSView!
    private var lockButton: NSButton!
    private var settingsButton: NSButton!
    private var moreButton: NSButton!

    // Audio control card
    private var muteButton: NSButton!
    private var levelMeterView: LevelMeterView!
    private var meterDot: NSView!
    private var meterStatusLabel: NSTextField!
    private var meterStatusRow: NSStackView!
    private var permissionButton: NSButton!
    private var volumeSlider: NSSlider!
    private var volumeLabel: NSTextField!
    private var isDraggingSlider = false

    // Active apps card
    private var activeAppsStack: NSStackView!
    private var activeAppsSpacer: NSLayoutConstraint!
    private var activeCountPill: NSView!
    private var activeCountLabel: NSTextField!

    // Mode & status
    private var modeSegment: NSSegmentedControl!
    private var statusLabel: NSTextField!
    private var unlockButton: NSButton!

    // Devices list
    private var devicesCountLabel: NSTextField!
    private var devicesScrollView: NSScrollView!
    private var devicesScrollHeight: NSLayoutConstraint!
    private var devicesStack: NSStackView!

    // Paired offline Bluetooth devices
    private var pairedBTCard: NSGlassEffectView!
    private var pairedBTCountLabel: NSTextField!
    private var pairedBTStack: NSStackView!

    // Footer
    private var footerLogLabel: NSTextField!

    private var isVisible = false
    private let timeFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "HH:mm"
        return df
    }()

    init(
        monitor: AudioMonitor,
        engine: SwitchingEngine,
        meter: InputLevelMeter,
        onOpenSettings: @escaping (String?) -> Void
    ) {
        self.monitor = monitor
        self.engine = engine
        self.meter = meter
        self.onOpenSettings = onOpenSettings
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadView() {
        let contentWidth = Theme.popoverWidth - Theme.outerPadding * 2
        let base = NSView(frame: NSRect(x: 0, y: 0, width: Theme.popoverWidth, height: 500))
        base.translatesAutoresizingMaskIntoConstraints = false
        self.view = base

        containerView = NSGlassEffectContainerView()
        containerView.translatesAutoresizingMaskIntoConstraints = false
        containerView.spacing = 10
        base.addSubview(containerView)

        let innerContent = NSView()
        innerContent.translatesAutoresizingMaskIntoConstraints = false
        containerView.contentView = innerContent

        rootStack = NSStackView()
        rootStack.translatesAutoresizingMaskIntoConstraints = false
        rootStack.orientation = .vertical
        rootStack.alignment = .leading
        rootStack.spacing = 10
        innerContent.addSubview(rootStack)

        NSLayoutConstraint.activate([
            base.widthAnchor.constraint(equalToConstant: Theme.popoverWidth),

            containerView.leadingAnchor.constraint(equalTo: base.leadingAnchor),
            containerView.trailingAnchor.constraint(equalTo: base.trailingAnchor),
            containerView.topAnchor.constraint(equalTo: base.topAnchor),
            containerView.bottomAnchor.constraint(equalTo: base.bottomAnchor),

            innerContent.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            innerContent.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            innerContent.topAnchor.constraint(equalTo: containerView.topAnchor),
            innerContent.bottomAnchor.constraint(equalTo: containerView.bottomAnchor),

            rootStack.leadingAnchor.constraint(equalTo: innerContent.leadingAnchor, constant: Theme.outerPadding),
            rootStack.trailingAnchor.constraint(equalTo: innerContent.trailingAnchor, constant: -Theme.outerPadding),
            rootStack.topAnchor.constraint(equalTo: innerContent.topAnchor, constant: Theme.outerPadding),
            rootStack.bottomAnchor.constraint(equalTo: innerContent.bottomAnchor, constant: -Theme.outerPadding)
        ])

        // Add each section with an EXPLICIT full-width constraint so nothing ever shrinks or drifts right
        let sections: [NSView] = [
            buildHeaderCard(),
            buildAudioControlCard(),
            buildActiveAppsCard(),
            buildModeBar(fullWidth: contentWidth),
            buildDevicesCard(),
            buildPairedBluetoothCard(),
            buildFooter()
        ]
        for section in sections {
            rootStack.addArrangedSubview(section)
            section.widthAnchor.constraint(equalToConstant: contentWidth).isActive = true
        }

        meter.onLevelUpdate = { [weak self] level, peak in
            guard let self else { return }
            let isMuted = self.monitor.snapshot.controlState.isMuted
            self.levelMeterView.update(level: level, peak: peak, isMuted: isMuted)
        }
        meter.onPermissionChange = { [weak self] perm in
            self?.updateMeterPermissionUI(perm)
        }

        NotificationCenter.default.addObserver(self, selector: #selector(handleDataUpdate), name: .audioSnapshotDidChange, object: monitor)
        NotificationCenter.default.addObserver(self, selector: #selector(handleDataUpdate), name: .switchStateDidChange, object: engine)
        NotificationCenter.default.addObserver(self, selector: #selector(handleDataUpdate), name: .configDidChange, object: ConfigStore.shared)
        NotificationCenter.default.addObserver(self, selector: #selector(handleDataUpdate), name: .pairedBluetoothDidChange, object: BluetoothAudioManager.shared)

        refresh()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        meter.stop()
    }

    func popoverWillBecomeVisible() {
        isVisible = true
        BluetoothAudioManager.shared.refreshPairedDevices()
        refresh()
        meter.start(deviceID: monitor.snapshot.defaultDeviceID)
    }

    func popoverDidHide() {
        isVisible = false
        meter.stop()
    }

    // MARK: - Build Cards

    private func buildHeaderCard() -> NSView {
        let card = Theme.makeGlassCard(style: .regular, cornerRadius: 18)
        let content = NSView()
        Theme.embed(content, in: card)

        heroBadgeContainer = NSView()
        heroBadgeContainer.translatesAutoresizingMaskIntoConstraints = false

        heroNameLabel = NSTextField(labelWithString: "正在读取…")
        heroNameLabel.translatesAutoresizingMaskIntoConstraints = false
        heroNameLabel.font = .systemFont(ofSize: 13.5, weight: .semibold)
        heroNameLabel.textColor = .labelColor
        heroNameLabel.lineBreakMode = .byTruncatingTail
        heroNameLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        heroSubtitleLabel = NSTextField(labelWithString: "")
        heroSubtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        heroSubtitleLabel.font = .systemFont(ofSize: 11, weight: .regular)
        heroSubtitleLabel.textColor = .secondaryLabelColor
        heroSubtitleLabel.lineBreakMode = .byTruncatingTail

        heroWarningPill = Theme.makeBadgePill(
            text: "通话音质",
            textColor: .systemOrange,
            bgColor: NSColor.systemOrange.withAlphaComponent(0.16)
        )
        heroWarningPill.isHidden = true

        let subRow = NSStackView(views: [heroSubtitleLabel, heroWarningPill])
        subRow.translatesAutoresizingMaskIntoConstraints = false
        subRow.orientation = .horizontal
        subRow.alignment = .centerY
        subRow.spacing = 6

        let textStack = NSStackView(views: [heroNameLabel, subRow])
        textStack.translatesAutoresizingMaskIntoConstraints = false
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = 2

        lockButton = Theme.makeGlassButton(
            imageName: "IconUnlock",
            tooltip: "锁定当前话筒",
            diameter: 28,
            target: self,
            action: #selector(handleToggleLock)
        )
        settingsButton = Theme.makeGlassButton(
            imageName: "IconSettings",
            tooltip: "打开设置",
            diameter: 28,
            target: self,
            action: #selector(handleOpenSettings)
        )
        moreButton = Theme.makeGlassButton(
            imageName: "IconMore",
            tooltip: "更多操作",
            diameter: 28,
            target: self,
            action: #selector(handleMoreMenu(_:))
        )

        let btnStack = NSStackView(views: [lockButton, settingsButton, moreButton])
        btnStack.translatesAutoresizingMaskIntoConstraints = false
        btnStack.orientation = .horizontal
        btnStack.spacing = 6

        content.addSubview(heroBadgeContainer)
        content.addSubview(textStack)
        content.addSubview(btnStack)

        NSLayoutConstraint.activate([
            card.heightAnchor.constraint(equalToConstant: 64),

            heroBadgeContainer.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 12),
            heroBadgeContainer.centerYAnchor.constraint(equalTo: content.centerYAnchor),
            heroBadgeContainer.widthAnchor.constraint(equalToConstant: 40),
            heroBadgeContainer.heightAnchor.constraint(equalToConstant: 40),

            textStack.leadingAnchor.constraint(equalTo: heroBadgeContainer.trailingAnchor, constant: 10),
            textStack.centerYAnchor.constraint(equalTo: content.centerYAnchor),
            textStack.trailingAnchor.constraint(lessThanOrEqualTo: btnStack.leadingAnchor, constant: -10),

            btnStack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -12),
            btnStack.centerYAnchor.constraint(equalTo: content.centerYAnchor)
        ])

        return card
    }

    private func buildAudioControlCard() -> NSView {
        let card = Theme.makeGlassCard(style: .regular, cornerRadius: 16)
        let content = NSView()
        Theme.embed(content, in: card)

        muteButton = Theme.makeGlassButton(
            imageName: "IconMicOn",
            tooltip: "一键静音 / 取消静音",
            diameter: 42,
            target: self,
            action: #selector(handleToggleMute)
        )

        levelMeterView = LevelMeterView()
        levelMeterView.translatesAutoresizingMaskIntoConstraints = false

        meterDot = NSView()
        meterDot.translatesAutoresizingMaskIntoConstraints = false
        meterDot.wantsLayer = true
        meterDot.layer?.cornerRadius = 3
        meterDot.layer?.backgroundColor = NSColor.systemGreen.cgColor
        NSLayoutConstraint.activate([
            meterDot.widthAnchor.constraint(equalToConstant: 6),
            meterDot.heightAnchor.constraint(equalToConstant: 6)
        ])

        meterStatusLabel = NSTextField(labelWithString: "实时")
        meterStatusLabel.translatesAutoresizingMaskIntoConstraints = false
        meterStatusLabel.font = .systemFont(ofSize: 10.5, weight: .medium)
        meterStatusLabel.textColor = .secondaryLabelColor
        meterStatusLabel.setContentHuggingPriority(.required, for: .horizontal)
        meterStatusLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        meterStatusRow = NSStackView(views: [meterDot, meterStatusLabel])
        meterStatusRow.translatesAutoresizingMaskIntoConstraints = false
        meterStatusRow.orientation = .horizontal
        meterStatusRow.alignment = .centerY
        meterStatusRow.spacing = 4
        meterStatusRow.setContentHuggingPriority(.required, for: .horizontal)
        meterStatusRow.setContentCompressionResistancePriority(.required, for: .horizontal)

        permissionButton = Theme.makeCapsuleGlassButton(
            title: "授权麦克风",
            tintColor: .systemOrange,
            target: self,
            action: #selector(handleOpenMicPrivacy)
        )
        permissionButton.isHidden = true
        permissionButton.setContentHuggingPriority(.required, for: .horizontal)
        permissionButton.setContentCompressionResistancePriority(.required, for: .horizontal)

        volumeSlider = NSSlider(value: 1.0, minValue: 0.0, maxValue: 1.0, target: self, action: #selector(handleVolumeChanged(_:)))
        volumeSlider.translatesAutoresizingMaskIntoConstraints = false
        volumeSlider.controlSize = .small
        volumeSlider.isContinuous = true
        volumeSlider.setContentHuggingPriority(.defaultLow, for: .horizontal)
        volumeSlider.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        volumeLabel = NSTextField(labelWithString: "100%")
        volumeLabel.translatesAutoresizingMaskIntoConstraints = false
        volumeLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
        volumeLabel.textColor = .secondaryLabelColor
        volumeLabel.alignment = .right
        volumeLabel.setContentHuggingPriority(.required, for: .horizontal)
        volumeLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        content.addSubview(muteButton)
        content.addSubview(levelMeterView)
        content.addSubview(meterStatusRow)
        content.addSubview(permissionButton)
        content.addSubview(volumeSlider)
        content.addSubview(volumeLabel)

        NSLayoutConstraint.activate([
            card.heightAnchor.constraint(equalToConstant: 68),

            muteButton.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 12),
            muteButton.centerYAnchor.constraint(equalTo: content.centerYAnchor),

            // Top row: Live meter bar stretched edge-to-edge -> status pill
            levelMeterView.leadingAnchor.constraint(equalTo: muteButton.trailingAnchor, constant: 14),
            levelMeterView.topAnchor.constraint(equalTo: content.topAnchor, constant: 17),
            levelMeterView.heightAnchor.constraint(equalToConstant: 12),
            levelMeterView.trailingAnchor.constraint(equalTo: meterStatusRow.leadingAnchor, constant: -10),

            meterStatusRow.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -12),
            meterStatusRow.centerYAnchor.constraint(equalTo: levelMeterView.centerYAnchor),

            permissionButton.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -12),
            permissionButton.centerYAnchor.constraint(equalTo: levelMeterView.centerYAnchor),

            // Bottom row: Full-width gain slider -> percentage label
            volumeSlider.leadingAnchor.constraint(equalTo: muteButton.trailingAnchor, constant: 14),
            volumeSlider.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -13),
            volumeSlider.trailingAnchor.constraint(equalTo: volumeLabel.leadingAnchor, constant: -10),

            volumeLabel.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -12),
            volumeLabel.centerYAnchor.constraint(equalTo: volumeSlider.centerYAnchor),
            volumeLabel.widthAnchor.constraint(equalToConstant: 38)
        ])

        return card
    }

    private func buildActiveAppsCard() -> NSView {
        let card = Theme.makeGlassCard(style: .regular, cornerRadius: 14)
        let content = NSView()
        Theme.embed(content, in: card)

        let title = Theme.makeSectionHeader("正在使用话筒")

        let countPill = NSView()
        countPill.translatesAutoresizingMaskIntoConstraints = false
        countPill.wantsLayer = true
        countPill.layer?.cornerRadius = 7
        countPill.layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.08).cgColor
        activeCountLabel = NSTextField(labelWithString: "无占用")
        activeCountLabel.translatesAutoresizingMaskIntoConstraints = false
        activeCountLabel.font = .monospacedDigitSystemFont(ofSize: 10, weight: .semibold)
        activeCountLabel.textColor = .secondaryLabelColor
        countPill.addSubview(activeCountLabel)
        activeCountPill = countPill

        NSLayoutConstraint.activate([
            activeCountLabel.leadingAnchor.constraint(equalTo: countPill.leadingAnchor, constant: 7),
            activeCountLabel.trailingAnchor.constraint(equalTo: countPill.trailingAnchor, constant: -7),
            activeCountLabel.topAnchor.constraint(equalTo: countPill.topAnchor, constant: 2),
            activeCountLabel.bottomAnchor.constraint(equalTo: countPill.bottomAnchor, constant: -2)
        ])

        activeAppsStack = NSStackView()
        activeAppsStack.translatesAutoresizingMaskIntoConstraints = false
        activeAppsStack.orientation = .vertical
        activeAppsStack.alignment = .leading
        activeAppsStack.spacing = 6

        content.addSubview(title)
        content.addSubview(countPill)
        content.addSubview(activeAppsStack)

        activeAppsSpacer = activeAppsStack.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 0)

        NSLayoutConstraint.activate([
            title.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 12),
            title.topAnchor.constraint(equalTo: content.topAnchor, constant: 10),

            countPill.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -12),
            countPill.centerYAnchor.constraint(equalTo: title.centerYAnchor),

            activeAppsSpacer,
            activeAppsStack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 12),
            activeAppsStack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -12),
            activeAppsStack.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -10)
        ])

        return card
    }

    private func buildModeBar(fullWidth: CGFloat) -> NSView {
        let holder = NSView()
        holder.translatesAutoresizingMaskIntoConstraints = false

        modeSegment = NSSegmentedControl(
            labels: SwitchingMode.allCases.map(\.title),
            trackingMode: .selectOne,
            target: self,
            action: #selector(handleModeChanged(_:))
        )
        modeSegment.translatesAutoresizingMaskIntoConstraints = false
        modeSegment.controlSize = .regular
        modeSegment.segmentStyle = .automatic
        modeSegment.borderShape = .capsule
        modeSegment.segmentDistribution = .fillEqually
        modeSegment.selectedSegmentBezelColor = nil

        statusLabel = NSTextField(labelWithString: "自动管理中")
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        statusLabel.font = .systemFont(ofSize: 10.5, weight: .regular)
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.lineBreakMode = .byTruncatingTail
        statusLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        unlockButton = Theme.makeCapsuleGlassButton(
            title: "恢复自动",
            tintColor: .systemOrange,
            target: self,
            action: #selector(handleUnlock)
        )
        unlockButton.isHidden = true
        unlockButton.setContentHuggingPriority(.required, for: .horizontal)

        holder.addSubview(modeSegment)
        holder.addSubview(statusLabel)
        holder.addSubview(unlockButton)

        NSLayoutConstraint.activate([
            modeSegment.leadingAnchor.constraint(equalTo: holder.leadingAnchor),
            modeSegment.trailingAnchor.constraint(equalTo: holder.trailingAnchor),
            modeSegment.topAnchor.constraint(equalTo: holder.topAnchor, constant: 2),

            statusLabel.leadingAnchor.constraint(equalTo: holder.leadingAnchor, constant: 4),
            statusLabel.topAnchor.constraint(equalTo: modeSegment.bottomAnchor, constant: 7),
            statusLabel.trailingAnchor.constraint(lessThanOrEqualTo: unlockButton.leadingAnchor, constant: -8),
            statusLabel.bottomAnchor.constraint(equalTo: holder.bottomAnchor, constant: -4),
            statusLabel.heightAnchor.constraint(greaterThanOrEqualToConstant: 18),

            unlockButton.trailingAnchor.constraint(equalTo: holder.trailingAnchor, constant: -2),
            unlockButton.centerYAnchor.constraint(equalTo: statusLabel.centerYAnchor)
        ])

        return holder
    }

    private func buildDevicesCard() -> NSView {
        let card = Theme.makeGlassCard(style: .regular, cornerRadius: 16)
        let content = NSView()
        Theme.embed(content, in: card)

        let title = Theme.makeSectionHeader("话筒输入设备")

        devicesCountLabel = NSTextField(labelWithString: "")
        devicesCountLabel.translatesAutoresizingMaskIntoConstraints = false
        devicesCountLabel.font = .monospacedDigitSystemFont(ofSize: 10, weight: .medium)
        devicesCountLabel.textColor = .tertiaryLabelColor

        devicesStack = NSStackView()
        devicesStack.translatesAutoresizingMaskIntoConstraints = false
        devicesStack.orientation = .vertical
        devicesStack.alignment = .leading
        devicesStack.spacing = 4

        let docView = FlippedView()
        docView.translatesAutoresizingMaskIntoConstraints = false
        docView.addSubview(devicesStack)

        devicesScrollView = NSScrollView()
        devicesScrollView.translatesAutoresizingMaskIntoConstraints = false
        devicesScrollView.drawsBackground = false
        devicesScrollView.hasVerticalScroller = true
        devicesScrollView.autohidesScrollers = true
        devicesScrollView.borderType = .noBorder
        devicesScrollView.documentView = docView

        devicesScrollHeight = devicesScrollView.heightAnchor.constraint(equalToConstant: 146)

        content.addSubview(title)
        content.addSubview(devicesCountLabel)
        content.addSubview(devicesScrollView)

        NSLayoutConstraint.activate([
            title.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 12),
            title.topAnchor.constraint(equalTo: content.topAnchor, constant: 10),

            devicesCountLabel.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -12),
            devicesCountLabel.centerYAnchor.constraint(equalTo: title.centerYAnchor),

            devicesScrollView.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 8),
            devicesScrollView.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -8),
            devicesScrollView.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 8),
            devicesScrollView.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -8),
            devicesScrollHeight,

            docView.widthAnchor.constraint(equalTo: devicesScrollView.widthAnchor),
            devicesStack.leadingAnchor.constraint(equalTo: docView.leadingAnchor),
            devicesStack.trailingAnchor.constraint(equalTo: docView.trailingAnchor),
            devicesStack.topAnchor.constraint(equalTo: docView.topAnchor),
            devicesStack.bottomAnchor.constraint(equalTo: docView.bottomAnchor)
        ])

        return card
    }

    private func buildPairedBluetoothCard() -> NSView {
        let card = Theme.makeGlassCard(style: .regular, cornerRadius: 16)
        let content = NSView()
        Theme.embed(content, in: card)

        let title = Theme.makeSectionHeader("已配对蓝牙音频")

        pairedBTCountLabel = NSTextField(labelWithString: "")
        pairedBTCountLabel.translatesAutoresizingMaskIntoConstraints = false
        pairedBTCountLabel.font = .monospacedDigitSystemFont(ofSize: 10, weight: .medium)
        pairedBTCountLabel.textColor = .tertiaryLabelColor

        pairedBTStack = NSStackView()
        pairedBTStack.translatesAutoresizingMaskIntoConstraints = false
        pairedBTStack.orientation = .vertical
        pairedBTStack.alignment = .leading
        pairedBTStack.spacing = 6

        content.addSubview(title)
        content.addSubview(pairedBTCountLabel)
        content.addSubview(pairedBTStack)

        NSLayoutConstraint.activate([
            title.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 12),
            title.topAnchor.constraint(equalTo: content.topAnchor, constant: 10),

            pairedBTCountLabel.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -12),
            pairedBTCountLabel.centerYAnchor.constraint(equalTo: title.centerYAnchor),

            pairedBTStack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 10),
            pairedBTStack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -10),
            pairedBTStack.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 8),
            pairedBTStack.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -10)
        ])

        pairedBTCard = card
        pairedBTCard.isHidden = true
        return card
    }

    private func buildFooter() -> NSView {
        let row = NSView()
        row.translatesAutoresizingMaskIntoConstraints = false

        footerLogLabel = NSTextField(labelWithString: "右键菜单栏图标可快速静音或切换")
        footerLogLabel.translatesAutoresizingMaskIntoConstraints = false
        footerLogLabel.font = .systemFont(ofSize: 10, weight: .regular)
        footerLogLabel.textColor = .tertiaryLabelColor
        footerLogLabel.lineBreakMode = .byTruncatingTail

        let settingsLink = NSButton(title: "设置…", target: self, action: #selector(handleOpenSettings))
        settingsLink.translatesAutoresizingMaskIntoConstraints = false
        settingsLink.isBordered = false
        settingsLink.font = .systemFont(ofSize: 10.5, weight: .medium)
        settingsLink.contentTintColor = .secondaryLabelColor
        settingsLink.setContentHuggingPriority(.required, for: .horizontal)

        row.addSubview(footerLogLabel)
        row.addSubview(settingsLink)

        NSLayoutConstraint.activate([
            row.heightAnchor.constraint(equalToConstant: 16),
            footerLogLabel.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 4),
            footerLogLabel.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            footerLogLabel.trailingAnchor.constraint(lessThanOrEqualTo: settingsLink.leadingAnchor, constant: -8),

            settingsLink.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -4),
            settingsLink.centerYAnchor.constraint(equalTo: row.centerYAnchor)
        ])

        return row
    }

    // MARK: - Refresh

    @objc private func handleDataUpdate() {
        refresh()
        if isVisible {
            meter.switchDevice(to: monitor.snapshot.defaultDeviceID)
        }
    }

    func refresh() {
        guard isViewLoaded else { return }
        let snapshot = monitor.snapshot
        let cfg = ConfigStore.shared.config

        // Header
        heroBadgeContainer.subviews.forEach { $0.removeFromSuperview() }
        if let current = snapshot.defaultEndpoint {
            let badge = Theme.makeDeviceBadge(
                for: current.category,
                assetName: DeviceIconResolver.assetName(for: current),
                size: 40,
                iconSize: 22
            )
            heroBadgeContainer.addSubview(badge)
            NSLayoutConstraint.activate([
                badge.centerXAnchor.constraint(equalTo: heroBadgeContainer.centerXAnchor),
                badge.centerYAnchor.constraint(equalTo: heroBadgeContainer.centerYAnchor)
            ])
            heroNameLabel.stringValue = ConfigStore.shared.displayName(for: current)
            heroSubtitleLabel.stringValue = current.transportDescription
            heroWarningPill.isHidden = !current.category.isBluetooth
        } else {
            let badge = Theme.makeDeviceBadge(for: .other, size: 40, iconSize: 22)
            heroBadgeContainer.addSubview(badge)
            NSLayoutConstraint.activate([
                badge.centerXAnchor.constraint(equalTo: heroBadgeContainer.centerXAnchor),
                badge.centerYAnchor.constraint(equalTo: heroBadgeContainer.centerYAnchor)
            ])
            heroNameLabel.stringValue = "无可用话筒"
            heroSubtitleLabel.stringValue = "请连接输入设备"
            heroWarningPill.isHidden = true
        }

        let isLocked = (engine.manualLockEndpointID != nil)
        lockButton.image = NSImage(named: isLocked ? "IconLock" : "IconUnlock")
        lockButton.bezelColor = isLocked ? .systemOrange : nil
        lockButton.toolTip = isLocked ? "解除手动锁定" : "锁定当前话筒"

        // Audio control card
        let ctl = snapshot.controlState
        muteButton.isEnabled = ctl.canMute && snapshot.defaultEndpoint != nil
        muteButton.image = NSImage(named: ctl.isMuted ? "IconMicOff" : "IconMicOn")
        muteButton.bezelColor = ctl.isMuted ? .systemRed : nil
        muteButton.contentTintColor = ctl.isMuted ? .white : .labelColor

        if !isDraggingSlider {
            volumeSlider.doubleValue = Double(ctl.volume)
        }
        volumeSlider.isEnabled = ctl.isVolumeSettable && snapshot.defaultEndpoint != nil
        volumeSlider.toolTip = ctl.isVolumeSettable ? "调节输入增益" : "此设备不支持软件增益调节"
        volumeLabel.stringValue = ctl.isMuted ? "静音" : "\(Int(round(ctl.volume * 100)))%"
        volumeLabel.textColor = ctl.isMuted ? .systemRed : .secondaryLabelColor

        updateMeterPermissionUI(InputLevelMeter.permissionState)

        // Active apps (compact single-line when idle!)
        activeAppsStack.arrangedSubviews.forEach {
            activeAppsStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        if snapshot.activeApps.isEmpty {
            activeCountLabel.stringValue = "无占用"
            activeCountLabel.textColor = .secondaryLabelColor
            activeCountPill.layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.08).cgColor
            activeAppsSpacer.constant = 0
        } else {
            activeCountLabel.stringValue = "\(snapshot.activeApps.count) 个活跃"
            activeCountLabel.textColor = .systemOrange
            activeCountPill.layer?.backgroundColor = NSColor.systemOrange.withAlphaComponent(0.20).cgColor
            activeAppsSpacer.constant = 8
            for app in snapshot.activeApps.prefix(4) {
                let row = makeActiveAppRow(app)
                activeAppsStack.addArrangedSubview(row)
                row.widthAnchor.constraint(equalTo: activeAppsStack.widthAnchor).isActive = true
            }
        }

        // Mode & status
        modeSegment.selectedSegment = cfg.switchingMode == .priority ? 0 : 1
        statusLabel.stringValue = engine.lastStatusSummary
        unlockButton.isHidden = !isLocked

        // Devices list
        devicesStack.arrangedSubviews.forEach {
            devicesStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }

        let visibleEndpoints = snapshot.endpoints
            .filter { !cfg.hiddenEndpointIDs.contains($0.id) }
            .sorted { lhs, rhs in
                let lr = ConfigStore.shared.priorityRank(for: lhs.id)
                let rr = ConfigStore.shared.priorityRank(for: rhs.id)
                if lr != rr { return lr < rr }
                return lhs.effectiveName.localizedCaseInsensitiveCompare(rhs.effectiveName) == .orderedAscending
            }

        devicesCountLabel.stringValue = "\(visibleEndpoints.count) 台在线"

        if visibleEndpoints.isEmpty {
            let empty = NSTextField(wrappingLabelWithString: "没有可显示的输入设备（可在设置中恢复隐藏设备）")
            empty.font = .systemFont(ofSize: 11.5)
            empty.textColor = .tertiaryLabelColor
            devicesStack.addArrangedSubview(empty)
            empty.widthAnchor.constraint(equalTo: devicesStack.widthAnchor).isActive = true
            devicesScrollHeight.constant = 40
        } else {
            for ep in visibleEndpoints {
                let rank = ConfigStore.shared.priorityRank(for: ep.id)
                let row = DeviceRowView(
                    endpoint: ep,
                    displayName: ConfigStore.shared.displayName(for: ep),
                    priorityRank: rank,
                    isLocked: isLocked && engine.manualLockEndpointID == ep.id
                )
                row.onSelect = { [weak self] target in
                    self?.engine.selectManually(endpoint: target, lock: false)
                }
                row.onSelectAndLock = { [weak self] target in
                    self?.engine.selectManually(endpoint: target, lock: true)
                }
                row.onMoveToTop = { target in
                    ConfigStore.shared.movePriorityToTop(target.id)
                }
                row.onRename = { [weak self] target in
                    self?.promptRename(for: target)
                }
                row.onHide = { target in
                    ConfigStore.shared.setHidden(target.id, hidden: true)
                }
                row.onDisconnectBluetooth = { target in
                    BluetoothAudioManager.shared.disconnectMatching(endpoint: target)
                }
                devicesStack.addArrangedSubview(row)
                row.widthAnchor.constraint(equalTo: devicesStack.widthAnchor).isActive = true
            }
            let rowCount = visibleEndpoints.count
            let totalH = CGFloat(rowCount) * 46 + CGFloat(max(0, rowCount - 1)) * 4
            devicesScrollHeight.constant = min(totalH, 250)
        }

        // Paired / offline Bluetooth audio devices
        let offlineBT = BluetoothAudioManager.shared.offlinePairedDevices(excluding: snapshot.endpoints)
        pairedBTStack.arrangedSubviews.forEach {
            pairedBTStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        if offlineBT.isEmpty {
            pairedBTCard.isHidden = true
        } else {
            pairedBTCard.isHidden = false
            pairedBTCountLabel.stringValue = "\(offlineBT.count) 台"
            for bt in offlineBT.prefix(5) {
                let row = makePairedBluetoothRow(bt)
                pairedBTStack.addArrangedSubview(row)
                row.widthAnchor.constraint(equalTo: pairedBTStack.widthAnchor).isActive = true
            }
        }

        // Footer log
        if let latest = cfg.switchLogs.first {
            footerLogLabel.stringValue = "\(timeFormatter.string(from: latest.timestamp)) · \(latest.reason)：\(latest.toName)"
        } else {
            footerLogLabel.stringValue = "右键菜单栏图标可快速静音或切换"
        }

        view.layoutSubtreeIfNeeded()
        let fitting = view.fittingSize
        if fitting.height > 100 {
            preferredContentSize = NSSize(width: Theme.popoverWidth, height: fitting.height)
        }
    }

    private func makePairedBluetoothRow(_ bt: PairedBluetoothDevice) -> NSView {
        let row = NSView()
        row.translatesAutoresizingMaskIntoConstraints = false

        let badge = Theme.makeDeviceBadge(
            for: bt.category,
            assetName: DeviceIconResolver.assetName(for: bt),
            size: 30,
            iconSize: 16
        )
        let nameLabel = NSTextField(labelWithString: bt.name)
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        nameLabel.font = .systemFont(ofSize: 12.5, weight: .medium)
        nameLabel.lineBreakMode = .byTruncatingTail
        nameLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let subText = bt.isConnecting ? "正在建立蓝牙连接…" : (bt.isConnected ? "已连接 · 未启用话筒" : "已配对 · 未连接")
        let subLabel = NSTextField(labelWithString: subText)
        subLabel.translatesAutoresizingMaskIntoConstraints = false
        subLabel.font = .systemFont(ofSize: 10.5, weight: .regular)
        subLabel.textColor = bt.isConnected ? .systemOrange : .secondaryLabelColor

        let stack = NSStackView(views: [nameLabel, subLabel])
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 1

        let btnTitle = bt.isConnecting ? "连接中…" : (bt.isConnected ? "断开" : "连接")
        let actionBtn = Theme.makeCapsuleGlassButton(
            title: btnTitle,
            minWidth: 54,
            target: self,
            action: bt.isConnected ? #selector(handleDisconnectPairedBT(_:)) : #selector(handleConnectPairedBT(_:))
        )
        actionBtn.isEnabled = !bt.isConnecting
        actionBtn.identifier = NSUserInterfaceItemIdentifier(bt.address)
        actionBtn.setContentHuggingPriority(.required, for: .horizontal)

        row.addSubview(badge)
        row.addSubview(stack)
        row.addSubview(actionBtn)

        NSLayoutConstraint.activate([
            row.heightAnchor.constraint(equalToConstant: 38),
            badge.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 2),
            badge.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            stack.leadingAnchor.constraint(equalTo: badge.trailingAnchor, constant: 10),
            stack.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: actionBtn.leadingAnchor, constant: -10),
            actionBtn.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -2),
            actionBtn.centerYAnchor.constraint(equalTo: row.centerYAnchor)
        ])
        return row
    }

    private func makeActiveAppRow(_ app: ActiveAudioApp) -> NSView {
        let row = NSView()
        row.translatesAutoresizingMaskIntoConstraints = false

        let iconView = NSImageView()
        iconView.translatesAutoresizingMaskIntoConstraints = false
        if let running = NSRunningApplication(processIdentifier: app.pid), let icon = running.icon {
            iconView.image = icon
        } else {
            iconView.image = NSImage(named: "DeviceMic")
        }

        let nameLabel = NSTextField(labelWithString: app.name)
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        nameLabel.font = .systemFont(ofSize: 12, weight: .medium)
        nameLabel.lineBreakMode = .byTruncatingTail

        let devText = app.deviceNames.isEmpty ? "跟随系统默认" : app.deviceNames.joined(separator: "、")
        let devLabel = NSTextField(labelWithString: devText)
        devLabel.translatesAutoresizingMaskIntoConstraints = false
        devLabel.font = .systemFont(ofSize: 10, weight: .regular)
        devLabel.textColor = .secondaryLabelColor
        devLabel.lineBreakMode = .byTruncatingTail

        let stack = NSStackView(views: [nameLabel, devLabel])
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 0

        row.addSubview(iconView)
        row.addSubview(stack)

        NSLayoutConstraint.activate([
            row.heightAnchor.constraint(equalToConstant: 32),
            iconView.leadingAnchor.constraint(equalTo: row.leadingAnchor),
            iconView.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 22),
            iconView.heightAnchor.constraint(equalToConstant: 22),
            stack.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 8),
            stack.centerYAnchor.constraint(equalTo: row.centerYAnchor)
        ])

        if !app.isUsingDefaultDevice {
            let pill = Theme.makeBadgePill(
                text: "固定设备",
                textColor: .systemOrange,
                bgColor: NSColor.systemOrange.withAlphaComponent(0.16)
            )
            row.addSubview(pill)
            NSLayoutConstraint.activate([
                stack.trailingAnchor.constraint(lessThanOrEqualTo: pill.leadingAnchor, constant: -6),
                pill.trailingAnchor.constraint(equalTo: row.trailingAnchor),
                pill.centerYAnchor.constraint(equalTo: row.centerYAnchor)
            ])
        } else {
            stack.trailingAnchor.constraint(lessThanOrEqualTo: row.trailingAnchor).isActive = true
        }
        return row
    }

    private func updateMeterPermissionUI(_ state: MicPermissionState) {
        let isMuted = monitor.snapshot.controlState.isMuted
        switch state {
        case .authorized:
            permissionButton.isHidden = true
            meterStatusRow.isHidden = false
            meterDot.layer?.backgroundColor = (isMuted ? NSColor.systemRed : NSColor.systemGreen).cgColor
            meterStatusLabel.stringValue = isMuted ? "已静音" : "实时"
            meterStatusLabel.textColor = isMuted ? .systemRed : .secondaryLabelColor
        case .notDetermined:
            permissionButton.isHidden = true
            meterStatusRow.isHidden = false
            meterDot.layer?.backgroundColor = NSColor.systemOrange.cgColor
            meterStatusLabel.stringValue = "待授权"
            meterStatusLabel.textColor = .secondaryLabelColor
        case .denied:
            permissionButton.isHidden = false
            meterStatusRow.isHidden = true
        }
    }

    // MARK: - Actions

    @objc private func handleToggleMute() {
        guard let current = monitor.snapshot.defaultEndpoint else { return }
        AudioDeviceController.toggleMute(for: current)
        monitor.refreshNow()
    }

    @objc private func handleVolumeChanged(_ sender: NSSlider) {
        guard let current = monitor.snapshot.defaultEndpoint else { return }
        let value = Float(sender.doubleValue)
        let event = NSApp.currentEvent
        isDraggingSlider = (event?.type == .leftMouseDragged || event?.type == .leftMouseDown)
        volumeLabel.stringValue = "\(Int(round(value * 100)))%"
        AudioDeviceController.setVolume(value, for: current)
        if !isDraggingSlider {
            monitor.refreshNow()
        }
    }

    @objc private func handleToggleLock() {
        if engine.manualLockEndpointID != nil {
            engine.unlock()
        } else if let current = monitor.snapshot.defaultEndpoint {
            engine.selectManually(endpoint: current, lock: true)
        }
    }

    @objc private func handleUnlock() {
        engine.unlock()
    }

    @objc private func handleModeChanged(_ sender: NSSegmentedControl) {
        let mode: SwitchingMode = sender.selectedSegment == 0 ? .priority : .perApp
        engine.setMode(mode)
    }

    @objc private func handleOpenSettings() {
        onOpenSettings(nil)
    }

    @objc private func handleOpenAbout() {
        onOpenSettings("about")
    }

    @objc private func handleOpenMicPrivacy() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func handleMoreMenu(_ sender: NSButton) {
        let menu = NSMenu()
        let refreshItem = NSMenuItem(title: "刷新设备列表", action: #selector(handleRefresh), keyEquivalent: "r")
        refreshItem.target = self
        menu.addItem(refreshItem)

        let soundPref = NSMenuItem(title: "打开系统声音设置…", action: #selector(handleOpenSoundSettings), keyEquivalent: "")
        soundPref.target = self
        menu.addItem(soundPref)

        let aboutItem = NSMenuItem(title: "关于 MicDock…", action: #selector(handleOpenAbout), keyEquivalent: "")
        aboutItem.target = self
        menu.addItem(aboutItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "退出 MicDock", action: #selector(handleQuit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height + 4), in: sender)
    }

    @objc private func handleRefresh() {
        BluetoothAudioManager.shared.refreshPairedDevices()
        monitor.refreshNow()
    }

    @objc private func handleConnectPairedBT(_ sender: NSButton) {
        guard let address = sender.identifier?.rawValue else { return }
        BluetoothAudioManager.shared.connect(address: address) { [weak self] _ in
            self?.monitor.refreshNow()
        }
    }

    @objc private func handleDisconnectPairedBT(_ sender: NSButton) {
        guard let address = sender.identifier?.rawValue else { return }
        BluetoothAudioManager.shared.disconnect(address: address) { [weak self] _ in
            self?.monitor.refreshNow()
        }
    }

    @objc private func handleOpenSoundSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Sound-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func handleQuit() {
        NSApp.terminate(nil)
    }

    private func promptRename(for endpoint: InputEndpoint) {
        let alert = NSAlert()
        alert.messageText = "重命名话筒"
        alert.informativeText = "原始名称：\(endpoint.effectiveName)"
        alert.addButton(withTitle: "保存")
        alert.addButton(withTitle: "恢复默认")
        alert.addButton(withTitle: "取消")

        let input = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        input.stringValue = ConfigStore.shared.displayName(for: endpoint)
        alert.accessoryView = input

        NSApp.activate(ignoringOtherApps: true)
        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
            ConfigStore.shared.setAlias(endpoint.id, alias: input.stringValue)
        } else if response == .alertSecondButtonReturn {
            ConfigStore.shared.setAlias(endpoint.id, alias: nil)
        }
    }
}
