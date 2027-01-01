import AppKit
import QuartzCore

private enum AboutMetadata {
    static var appName: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            ?? (Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String)
            ?? "MicDock"
    }

    static var shortVersion: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.0.0"
    }

    static var buildNumber: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String) ?? "1"
    }

    static var versionLabel: String {
        if buildNumber.isEmpty || buildNumber == shortVersion {
            return "Version \(shortVersion)"
        }
        return "Version \(shortVersion) (\(buildNumber))"
    }

    static var clipboardVersion: String {
        "\(appName) \(shortVersion) (\(buildNumber))"
    }

    static var diagnosticsString: String {
        let os = ProcessInfo.processInfo.operatingSystemVersion
        let osText = os.patchVersion > 0
            ? "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)"
            : "\(os.majorVersion).\(os.minorVersion)"
        #if arch(arm64)
        let arch = "Apple Silicon"
        #elseif arch(x86_64)
        let arch = "Intel"
        #else
        let arch = "Mac"
        #endif
        return "\(appName) \(shortVersion) (\(buildNumber)) · macOS \(osText) (\(arch))"
    }
}

private enum AboutBadgeStyle {
    case originalAsset(String)
    case tintedTemplate(String, NSColor)
    case monochromeTemplate(String)
}

private struct AboutRowItem {
    let title: String
    let subtitle: String?
    let badge: AboutBadgeStyle
    let trailingText: String?
    let url: URL?
    let action: (() -> Void)?

    init(
        title: String,
        subtitle: String? = nil,
        badge: AboutBadgeStyle,
        trailingText: String? = nil,
        url: URL? = nil,
        action: (() -> Void)? = nil
    ) {
        self.title = title
        self.subtitle = subtitle
        self.badge = badge
        self.trailingText = trailingText
        self.url = url
        self.action = action
    }
}

private final class InteractiveAboutRowView: NSView {
    private let item: AboutRowItem
    private var trackingArea: NSTrackingArea?
    private var isHovered = false {
        didSet { updateBackground() }
    }

    init(item: AboutRowItem) {
        self.item = item
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        // Do NOT set wantsLayer=true + cornerRadius inside NSGlassEffectView.contentView:
        // macOS 26/27 draws unintended nested glass bevels around layer-backed rounded subviews.
        buildUI()
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard isInteractive && isHovered else { return }
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 4, dy: 2), xRadius: 10, yRadius: 10)
        NSColor.labelColor.withAlphaComponent(0.06).setFill()
        path.fill()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private var isInteractive: Bool {
        item.url != nil || item.action != nil
    }

    private func buildUI() {
        let badgeView = makeAboutBadge(style: item.badge, size: 30)

        let titleLbl = NSTextField(labelWithString: item.title)
        titleLbl.translatesAutoresizingMaskIntoConstraints = false
        titleLbl.font = .systemFont(ofSize: 13, weight: .medium)
        titleLbl.textColor = .labelColor
        titleLbl.lineBreakMode = .byTruncatingTail

        let textStack = NSStackView(views: [titleLbl])
        textStack.translatesAutoresizingMaskIntoConstraints = false
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = 1.5

        if let subtitle = item.subtitle, !subtitle.isEmpty {
            let subLbl = NSTextField(wrappingLabelWithString: subtitle)
            subLbl.translatesAutoresizingMaskIntoConstraints = false
            subLbl.font = .systemFont(ofSize: 10.5)
            subLbl.textColor = .secondaryLabelColor
            textStack.addArrangedSubview(subLbl)
        }

        let trailingStack = NSStackView()
        trailingStack.translatesAutoresizingMaskIntoConstraints = false
        trailingStack.orientation = .horizontal
        trailingStack.alignment = .centerY
        trailingStack.spacing = 6
        trailingStack.setContentHuggingPriority(.required, for: .horizontal)
        trailingStack.setContentCompressionResistancePriority(.required, for: .horizontal)

        if let trailingText = item.trailingText {
            let pill = Theme.makeBadgePill(
                text: trailingText,
                textColor: .systemBlue,
                bgColor: NSColor.systemBlue.withAlphaComponent(0.14)
            )
            trailingStack.addArrangedSubview(pill)
        }

        if item.url != nil {
            let ext = NSImageView()
            ext.translatesAutoresizingMaskIntoConstraints = false
            let img = NSImage(named: "IconExternal")
            img?.isTemplate = true
            ext.image = img
            ext.contentTintColor = .tertiaryLabelColor
            NSLayoutConstraint.activate([
                ext.widthAnchor.constraint(equalToConstant: 13),
                ext.heightAnchor.constraint(equalToConstant: 13)
            ])
            trailingStack.addArrangedSubview(ext)
        } else if item.action != nil {
            let chev = NSImageView()
            chev.translatesAutoresizingMaskIntoConstraints = false
            chev.image = NSImage(systemSymbolName: "chevron.right", accessibilityDescription: nil)
            chev.contentTintColor = .tertiaryLabelColor
            NSLayoutConstraint.activate([
                chev.widthAnchor.constraint(equalToConstant: 10),
                chev.heightAnchor.constraint(equalToConstant: 12)
            ])
            trailingStack.addArrangedSubview(chev)
        }

        addSubview(badgeView)
        addSubview(textStack)
        addSubview(trailingStack)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(greaterThanOrEqualToConstant: item.subtitle == nil ? 42 : 48),

            badgeView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            badgeView.centerYAnchor.constraint(equalTo: centerYAnchor),

            textStack.leadingAnchor.constraint(equalTo: badgeView.trailingAnchor, constant: 12),
            textStack.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            textStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
            textStack.trailingAnchor.constraint(lessThanOrEqualTo: trailingStack.leadingAnchor, constant: -10),

            trailingStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            trailingStack.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    private func updateBackground() {
        guard isInteractive else { return }
        needsDisplay = true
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
        guard isInteractive else { return }
        let loc = convert(event.locationInWindow, from: nil)
        guard bounds.contains(loc) else { return }
        if let action = item.action {
            action()
        } else if let url = item.url {
            NSWorkspace.shared.open(url)
        }
    }
}

private func makeAboutBadge(style: AboutBadgeStyle, size: CGFloat) -> NSView {
    let box = NSView()
    box.translatesAutoresizingMaskIntoConstraints = false
    box.wantsLayer = true
    box.layer?.cornerRadius = size * 0.28
    box.layer?.cornerCurve = .continuous

    let iv = NSImageView()
    iv.translatesAutoresizingMaskIntoConstraints = false
    iv.imageScaling = .scaleProportionallyUpOrDown

    var iconSize = size * 0.56

    switch style {
    case .originalAsset(let name):
        let img = NSImage(named: name)
        iv.image = img
        iconSize = size - 2
        box.layer?.backgroundColor = NSColor.clear.cgColor
        box.layer?.borderWidth = 0
    case .tintedTemplate(let name, let tint):
        let img = NSImage(named: name)
        img?.isTemplate = true
        iv.image = img
        iv.contentTintColor = tint
        box.layer?.backgroundColor = tint.withAlphaComponent(0.15).cgColor
        box.layer?.borderWidth = 0.5
        box.layer?.borderColor = tint.withAlphaComponent(0.22).cgColor
    case .monochromeTemplate(let name):
        let img = NSImage(named: name)
        img?.isTemplate = true
        iv.image = img
        iv.contentTintColor = .labelColor
        box.layer?.backgroundColor = NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(calibratedWhite: 1.0, alpha: 0.14)
                : NSColor(calibratedWhite: 0.0, alpha: 0.08)
        }.cgColor
        box.layer?.borderWidth = 0.5
        box.layer?.borderColor = NSColor.labelColor.withAlphaComponent(0.10).cgColor
    }

    box.addSubview(iv)
    NSLayoutConstraint.activate([
        box.widthAnchor.constraint(equalToConstant: size),
        box.heightAnchor.constraint(equalToConstant: size),
        iv.centerXAnchor.constraint(equalTo: box.centerXAnchor),
        iv.centerYAnchor.constraint(equalTo: box.centerYAnchor),
        iv.widthAnchor.constraint(equalToConstant: iconSize),
        iv.heightAnchor.constraint(equalToConstant: iconSize)
    ])
    return box
}

// MARK: - Legal / License Document Sheet

private final class AboutDocumentSheetController: NSWindowController {
    init(title: String, body: String) {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 540, height: 460),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        panel.title = title
        panel.minSize = NSSize(width: 440, height: 340)
        super.init(window: panel)

        let root = NSView(frame: panel.contentRect(forFrameRect: panel.frame))
        panel.contentView = root

        let card = Theme.makeSettingsCard(cornerRadius: 14)
        let cardInner = NSView()
        Theme.embed(cardInner, in: card)

        let textView = NSTextView()
        textView.isEditable = false
        textView.isSelectable = true
        textView.drawsBackground = false
        textView.textContainerInset = NSSize(width: 12, height: 12)
        textView.font = .monospacedSystemFont(ofSize: 11.5, weight: .regular)
        textView.textColor = .labelColor
        textView.string = body
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.textContainer?.widthTracksTextView = true

        let scroll = NSScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.documentView = textView
        cardInner.addSubview(scroll)

        let closeBtn = Theme.makeCapsuleGlassButton(title: "完成", tintColor: .controlAccentColor, target: self, action: #selector(handleClose))

        root.addSubview(card)
        root.addSubview(closeBtn)

        NSLayoutConstraint.activate([
            card.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 18),
            card.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -18),
            card.topAnchor.constraint(equalTo: root.topAnchor, constant: 18),
            card.bottomAnchor.constraint(equalTo: closeBtn.topAnchor, constant: -12),

            scroll.leadingAnchor.constraint(equalTo: cardInner.leadingAnchor, constant: 4),
            scroll.trailingAnchor.constraint(equalTo: cardInner.trailingAnchor, constant: -4),
            scroll.topAnchor.constraint(equalTo: cardInner.topAnchor, constant: 4),
            scroll.bottomAnchor.constraint(equalTo: cardInner.bottomAnchor, constant: -4),

            closeBtn.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -18),
            closeBtn.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -14)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func handleClose() {
        guard let win = window else { return }
        win.sheetParent?.endSheet(win)
    }
}

// MARK: - AboutViewController (Pure AppKit, modeled after SteveMail AboutView)

final class AboutViewController: NSViewController {
    private var iconImageView: NSImageView!
    private var versionButton: NSButton!
    private var diagSubtitleLabel: NSTextField!
    private var diagCopyLabel: NSTextField!
    private var loveHeartView: NSImageView!
    private var loveCount = 0
    private var docSheet: AboutDocumentSheetController?
    private var versionResetWork: DispatchWorkItem?
    private var diagResetWork: DispatchWorkItem?

    override func loadView() {
        let root = NSView()
        self.view = root

        let scroll = NSScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true

        let doc = FlippedView()
        doc.translatesAutoresizingMaskIntoConstraints = false
        scroll.documentView = doc

        let stack = NSStackView()
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 14
        doc.addSubview(stack)

        root.addSubview(scroll)

        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: root.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: root.bottomAnchor),

            doc.widthAnchor.constraint(equalTo: scroll.widthAnchor),
            stack.leadingAnchor.constraint(equalTo: doc.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: doc.trailingAnchor, constant: -20),
            stack.topAnchor.constraint(equalTo: doc.topAnchor, constant: 12),
            stack.bottomAnchor.constraint(equalTo: doc.bottomAnchor, constant: -22)
        ])

        let sections: [NSView] = [
            buildHeaderSection(),
            buildSection(title: "关于 MicDock", content: buildOverviewCard()),
            buildSection(title: "版本与发布", content: buildGroupedCard(rows: [
                AboutRowItem(
                    title: "GitHub Releases",
                    subtitle: "github.com/zxfccmm4/MicDock/releases",
                    badge: .tintedTemplate("IconSparkles", .systemIndigo),
                    trailingText: "v\(AboutMetadata.shortVersion)",
                    url: URL(string: "https://github.com/zxfccmm4/MicDock/releases")
                ),
                AboutRowItem(
                    title: "更新日志（CHANGELOG）",
                    subtitle: "github.com/zxfccmm4/MicDock/blob/main/CHANGELOG.zh-CN.md",
                    badge: .tintedTemplate("IconDoc", .systemBlue),
                    url: URL(string: "https://github.com/zxfccmm4/MicDock/blob/main/CHANGELOG.zh-CN.md")
                ),
                AboutRowItem(
                    title: "复制系统信息",
                    subtitle: AboutMetadata.diagnosticsString,
                    badge: .tintedTemplate("IconCPU", .systemTeal),
                    trailingText: nil,
                    action: { [weak self] in self?.copyDiagnostics() }
                )
            ], captureDiagRow: true)),
            buildSection(title: "联系与反馈", content: buildGroupedCard(rows: [
                AboutRowItem(
                    title: "在 X (Twitter) 关注",
                    subtitle: "@st7evechou",
                    badge: .monochromeTemplate("BrandX"),
                    url: URL(string: "https://x.com/st7evechou")
                ),
                AboutRowItem(
                    title: "加入 Telegram",
                    subtitle: "@st7eve",
                    badge: .originalAsset("BrandTelegram"),
                    url: URL(string: "https://t.me/st7eve")
                ),
                AboutRowItem(
                    title: "发送反馈邮件",
                    subtitle: "zxfccmm@gmail.com",
                    badge: .originalAsset("BrandMail"),
                    url: URL(string: "mailto:zxfccmm@gmail.com?subject=Feedback%20for%20MicDock")
                ),
                AboutRowItem(
                    title: "GitHub 仓库",
                    subtitle: "github.com/zxfccmm4/MicDock",
                    badge: .monochromeTemplate("BrandGitHub"),
                    url: URL(string: "https://github.com/zxfccmm4/MicDock")
                )
            ])),
            buildSection(title: "关于与开源授权", content: buildGroupedCard(rows: [
                AboutRowItem(
                    title: "隐私与权限说明",
                    subtitle: "仅在展开面板时读取麦克风电平 · 零遥测、零云端上传",
                    badge: .tintedTemplate("IconShield", .systemGreen),
                    action: { [weak self] in
                        self?.presentDocument(title: "隐私与权限说明", body: Self.privacyText)
                    }
                ),
                AboutRowItem(
                    title: "开源许可协议（MIT）",
                    subtitle: "查看完整 MIT 协议文本",
                    badge: .monochromeTemplate("BrandOpenSource"),
                    action: { [weak self] in
                        self?.presentDocument(title: "开源许可协议（MIT）", body: Self.mitLicenseText)
                    }
                ),
                AboutRowItem(
                    title: "图标与第三方资源致谢",
                    subtitle: "Apple CDN · Philips CDN · Icons8 · Fluent 3D · Simple Icons · Solar",
                    badge: .originalAsset("BrandSwift"),
                    action: { [weak self] in
                        self?.presentDocument(title: "图标与第三方资源致谢", body: Self.iconCreditsText)
                    }
                ),
                AboutRowItem(
                    title: "Apple 系统原生框架",
                    subtitle: "AppKit · CoreAudio · AudioToolbox · AVFoundation · IOBluetooth · ServiceManagement",
                    badge: .monochromeTemplate("BrandApple"),
                    url: URL(string: "https://developer.apple.com")
                )
            ])),
            buildFooter()
        ]

        for s in sections {
            stack.addArrangedSubview(s)
            s.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
    }

    private func buildHeaderSection() -> NSView {
        let holder = NSView()
        holder.translatesAutoresizingMaskIntoConstraints = false

        // Subtle radial ambient glow behind AppIcon
        let glow = NSView()
        glow.translatesAutoresizingMaskIntoConstraints = false
        glow.wantsLayer = true
        let grad = CAGradientLayer()
        grad.type = .radial
        grad.colors = [
            NSColor.systemCyan.withAlphaComponent(0.32).cgColor,
            NSColor.systemBlue.withAlphaComponent(0.10).cgColor,
            NSColor.clear.cgColor
        ]
        grad.startPoint = CGPoint(x: 0.5, y: 0.5)
        grad.endPoint = CGPoint(x: 1.0, y: 1.0)
        grad.frame = CGRect(x: 0, y: 0, width: 128, height: 128)
        glow.layer?.addSublayer(grad)

        iconImageView = NSImageView()
        iconImageView.translatesAutoresizingMaskIntoConstraints = false
        iconImageView.wantsLayer = true
        iconImageView.image = NSApp.applicationIconImage
        iconImageView.imageScaling = .scaleProportionallyUpOrDown
        let click = NSClickGestureRecognizer(target: self, action: #selector(handleIconBounce))
        iconImageView.addGestureRecognizer(click)

        let titleLbl = NSTextField(labelWithString: AboutMetadata.appName)
        titleLbl.translatesAutoresizingMaskIntoConstraints = false
        titleLbl.font = .systemFont(ofSize: 22, weight: .bold)
        titleLbl.textColor = .labelColor

        let subLbl = NSTextField(labelWithString: "原生 macOS 菜单栏话筒切换工具 · 纯 AppKit & Liquid Glass")
        subLbl.translatesAutoresizingMaskIntoConstraints = false
        subLbl.font = .systemFont(ofSize: 12.5)
        subLbl.textColor = .secondaryLabelColor

        versionButton = Theme.makeCapsuleGlassButton(
            title: AboutMetadata.versionLabel,
            target: self,
            action: #selector(handleCopyVersion)
        )
        let copyImg = NSImage(named: "IconCopy")
        copyImg?.isTemplate = true
        copyImg?.size = NSSize(width: 12, height: 12)
        versionButton.image = copyImg
        versionButton.imagePosition = .imageTrailing
        versionButton.imageHugsTitle = true
        versionButton.toolTip = "点击复制版本号"

        let pillsRow = NSStackView()
        pillsRow.translatesAutoresizingMaskIntoConstraints = false
        pillsRow.orientation = .horizontal
        pillsRow.spacing = 6
        let tags: [(String, NSColor)] = [
            ("Pure AppKit", .systemBlue),
            ("Liquid Glass", .systemCyan),
            ("零第三方依赖", .systemGreen),
            ("CoreAudio", .systemIndigo)
        ]
        for (txt, color) in tags {
            pillsRow.addArrangedSubview(makeTagPill(text: txt, dotColor: color))
        }

        holder.addSubview(glow)
        holder.addSubview(iconImageView)
        holder.addSubview(titleLbl)
        holder.addSubview(subLbl)
        holder.addSubview(versionButton)
        holder.addSubview(pillsRow)

        NSLayoutConstraint.activate([
            glow.centerXAnchor.constraint(equalTo: holder.centerXAnchor),
            glow.topAnchor.constraint(equalTo: holder.topAnchor, constant: -8),
            glow.widthAnchor.constraint(equalToConstant: 128),
            glow.heightAnchor.constraint(equalToConstant: 128),

            iconImageView.centerXAnchor.constraint(equalTo: glow.centerXAnchor),
            iconImageView.centerYAnchor.constraint(equalTo: glow.centerYAnchor),
            iconImageView.widthAnchor.constraint(equalToConstant: 92),
            iconImageView.heightAnchor.constraint(equalToConstant: 92),

            titleLbl.centerXAnchor.constraint(equalTo: holder.centerXAnchor),
            titleLbl.topAnchor.constraint(equalTo: iconImageView.bottomAnchor, constant: 4),

            subLbl.centerXAnchor.constraint(equalTo: holder.centerXAnchor),
            subLbl.topAnchor.constraint(equalTo: titleLbl.bottomAnchor, constant: 3),

            versionButton.centerXAnchor.constraint(equalTo: holder.centerXAnchor),
            versionButton.topAnchor.constraint(equalTo: subLbl.bottomAnchor, constant: 10),

            pillsRow.centerXAnchor.constraint(equalTo: holder.centerXAnchor),
            pillsRow.topAnchor.constraint(equalTo: versionButton.bottomAnchor, constant: 10),
            pillsRow.bottomAnchor.constraint(equalTo: holder.bottomAnchor, constant: -4)
        ])

        return holder
    }

    private func makeTagPill(text: String, dotColor: NSColor) -> NSView {
        let pill = NSView()
        pill.translatesAutoresizingMaskIntoConstraints = false
        pill.wantsLayer = true
        pill.layer?.cornerRadius = 9
        pill.layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.06).cgColor
        pill.layer?.borderWidth = 0.5
        pill.layer?.borderColor = NSColor.labelColor.withAlphaComponent(0.10).cgColor

        let dot = NSView()
        dot.translatesAutoresizingMaskIntoConstraints = false
        dot.wantsLayer = true
        dot.layer?.cornerRadius = 2.5
        dot.layer?.backgroundColor = dotColor.cgColor

        let lbl = NSTextField(labelWithString: text)
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.font = .systemFont(ofSize: 10, weight: .medium)
        lbl.textColor = .secondaryLabelColor

        pill.addSubview(dot)
        pill.addSubview(lbl)
        NSLayoutConstraint.activate([
            dot.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: 8),
            dot.centerYAnchor.constraint(equalTo: pill.centerYAnchor),
            dot.widthAnchor.constraint(equalToConstant: 5),
            dot.heightAnchor.constraint(equalToConstant: 5),
            lbl.leadingAnchor.constraint(equalTo: dot.trailingAnchor, constant: 5),
            lbl.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -8),
            lbl.topAnchor.constraint(equalTo: pill.topAnchor, constant: 3),
            lbl.bottomAnchor.constraint(equalTo: pill.bottomAnchor, constant: -3)
        ])
        return pill
    }

    private func buildOverviewCard() -> NSView {
        let card = Theme.makeSettingsCard(cornerRadius: 14)
        let inner = NSView()
        Theme.embed(inner, in: card)

        let p1 = NSTextField(wrappingLabelWithString: "MicDock 是为 macOS 26 / 27 打造的轻量原生菜单栏话筒管理工具，纯 AppKit 构建，覆盖 AirPods、蓝牙耳机 / 条形音箱 / LE 设备、Type-C / USB 话筒、3.5mm 外接插孔及 iPhone / iPad 连续互通麦克风。")
        p1.translatesAutoresizingMaskIntoConstraints = false
        p1.font = .systemFont(ofSize: 12.5)
        p1.textColor = .labelColor

        let p2 = NSTextField(wrappingLabelWithString: "实时电平条仅在弹窗展开时采集，关闭即停，不常亮橙色指示灯，也不锁定蓝牙通话音质；支持优先级防抢占与按 App 规则双模式切换。")
        p2.translatesAutoresizingMaskIntoConstraints = false
        p2.font = .systemFont(ofSize: 11.5)
        p2.textColor = .secondaryLabelColor

        inner.addSubview(p1)
        inner.addSubview(p2)
        NSLayoutConstraint.activate([
            p1.leadingAnchor.constraint(equalTo: inner.leadingAnchor, constant: 16),
            p1.trailingAnchor.constraint(equalTo: inner.trailingAnchor, constant: -16),
            p1.topAnchor.constraint(equalTo: inner.topAnchor, constant: 14),
            p2.leadingAnchor.constraint(equalTo: inner.leadingAnchor, constant: 16),
            p2.trailingAnchor.constraint(equalTo: inner.trailingAnchor, constant: -16),
            p2.topAnchor.constraint(equalTo: p1.bottomAnchor, constant: 8),
            p2.bottomAnchor.constraint(equalTo: inner.bottomAnchor, constant: -14)
        ])
        return card
    }

    private func buildSection(title: String, content: NSView) -> NSView {
        let wrapper = NSView()
        wrapper.translatesAutoresizingMaskIntoConstraints = false
        let header = Theme.makeSectionHeader(title)
        wrapper.addSubview(header)
        wrapper.addSubview(content)
        NSLayoutConstraint.activate([
            header.leadingAnchor.constraint(equalTo: wrapper.leadingAnchor, constant: 6),
            header.topAnchor.constraint(equalTo: wrapper.topAnchor),
            content.leadingAnchor.constraint(equalTo: wrapper.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: wrapper.trailingAnchor),
            content.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 6),
            content.bottomAnchor.constraint(equalTo: wrapper.bottomAnchor)
        ])
        return wrapper
    }

    private func buildGroupedCard(rows: [AboutRowItem], captureDiagRow: Bool = false) -> NSView {
        let card = Theme.makeSettingsCard(cornerRadius: 14)
        let inner = NSView()
        Theme.embed(inner, in: card)

        let stack = NSStackView()
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 0
        inner.addSubview(stack)

        for (idx, item) in rows.enumerated() {
            let row = InteractiveAboutRowView(item: item)
            if captureDiagRow && item.title == "复制系统信息" {
                diagCopyLabel = findFirstBadgeText(in: row)
                _ = diagSubtitleLabel
            }
            stack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

            if idx < rows.count - 1 {
                let sep = NSView()
                sep.translatesAutoresizingMaskIntoConstraints = false
                sep.wantsLayer = true
                sep.layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.09).cgColor
                let wrap = NSView()
                wrap.translatesAutoresizingMaskIntoConstraints = false
                wrap.addSubview(sep)
                NSLayoutConstraint.activate([
                    wrap.heightAnchor.constraint(equalToConstant: 1),
                    sep.leadingAnchor.constraint(equalTo: wrap.leadingAnchor, constant: 54),
                    sep.trailingAnchor.constraint(equalTo: wrap.trailingAnchor, constant: -14),
                    sep.centerYAnchor.constraint(equalTo: wrap.centerYAnchor),
                    sep.heightAnchor.constraint(equalToConstant: 0.5)
                ])
                stack.addArrangedSubview(wrap)
                wrap.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
            }
        }

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: inner.leadingAnchor, constant: 4),
            stack.trailingAnchor.constraint(equalTo: inner.trailingAnchor, constant: -4),
            stack.topAnchor.constraint(equalTo: inner.topAnchor, constant: 4),
            stack.bottomAnchor.constraint(equalTo: inner.bottomAnchor, constant: -4)
        ])
        return card
    }

    private func findFirstBadgeText(in view: NSView) -> NSTextField? {
        nil
    }

    private func buildFooter() -> NSView {
        let holder = NSView()
        holder.translatesAutoresizingMaskIntoConstraints = false

        loveHeartView = NSImageView()
        loveHeartView.translatesAutoresizingMaskIntoConstraints = false
        let heartImg = NSImage(named: "IconHeart")
        heartImg?.isTemplate = true
        loveHeartView.image = heartImg
        loveHeartView.contentTintColor = .systemRed
        loveHeartView.wantsLayer = true

        let madeLbl = NSTextField(labelWithString: "Made with love by Steve")
        madeLbl.translatesAutoresizingMaskIntoConstraints = false
        madeLbl.font = .systemFont(ofSize: 11.5, weight: .medium)
        madeLbl.textColor = .secondaryLabelColor

        let loveRow = NSStackView(views: [loveHeartView, madeLbl])
        loveRow.translatesAutoresizingMaskIntoConstraints = false
        loveRow.orientation = .horizontal
        loveRow.alignment = .centerY
        loveRow.spacing = 5
        loveRow.addGestureRecognizer(NSClickGestureRecognizer(target: self, action: #selector(handleLoveTap)))

        let copyright = NSTextField(labelWithString: "© 2027 MicDock · MIT License")
        copyright.translatesAutoresizingMaskIntoConstraints = false
        copyright.font = .systemFont(ofSize: 10.5)
        copyright.textColor = .tertiaryLabelColor

        holder.addSubview(loveRow)
        holder.addSubview(copyright)

        NSLayoutConstraint.activate([
            loveHeartView.widthAnchor.constraint(equalToConstant: 13),
            loveHeartView.heightAnchor.constraint(equalToConstant: 13),

            loveRow.centerXAnchor.constraint(equalTo: holder.centerXAnchor),
            loveRow.topAnchor.constraint(equalTo: holder.topAnchor, constant: 4),

            copyright.centerXAnchor.constraint(equalTo: holder.centerXAnchor),
            copyright.topAnchor.constraint(equalTo: loveRow.bottomAnchor, constant: 4),
            copyright.bottomAnchor.constraint(equalTo: holder.bottomAnchor)
        ])

        return holder
    }

    // MARK: - Actions

    @objc private func handleIconBounce() {
        guard let layer = iconImageView.layer else { return }
        layer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        let anim = CAKeyframeAnimation(keyPath: "transform.rotation.z")
        anim.values = [0, 0.14, -0.10, 0.05, 0]
        anim.duration = 0.45
        layer.add(anim, forKey: "wiggle")
    }

    @objc private func handleCopyVersion() {
        copyToPasteboard(AboutMetadata.clipboardVersion)
        versionResetWork?.cancel()
        versionButton.title = "已复制"
        versionButton.bezelColor = .systemGreen
        let work = DispatchWorkItem { [weak self] in
            self?.versionButton.title = AboutMetadata.versionLabel
            self?.versionButton.bezelColor = nil
        }
        versionResetWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6, execute: work)
    }

    private func copyDiagnostics() {
        copyToPasteboard(AboutMetadata.diagnosticsString)
        diagResetWork?.cancel()
        versionButton.title = "已复制系统信息"
        versionButton.bezelColor = .systemTeal
        let work = DispatchWorkItem { [weak self] in
            self?.versionButton.title = AboutMetadata.versionLabel
            self?.versionButton.bezelColor = nil
        }
        diagResetWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6, execute: work)
    }

    @objc private func handleLoveTap() {
        loveCount += 1
        guard let layer = loveHeartView.layer else { return }
        let bounce = CAKeyframeAnimation(keyPath: "transform.scale")
        bounce.values = [1.0, 1.45, 0.92, 1.0]
        bounce.duration = 0.35
        layer.add(bounce, forKey: "bounce")
    }

    private func presentDocument(title: String, body: String) {
        guard let parentWindow = view.window else { return }
        let sheet = AboutDocumentSheetController(title: title, body: body)
        docSheet = sheet
        guard let sheetWin = sheet.window else { return }
        parentWindow.beginSheet(sheetWin) { [weak self] _ in
            self?.docSheet = nil
        }
    }

    private func copyToPasteboard(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
    }

    // MARK: - Legal & Credits Text

    private static let privacyText = """
    MicDock 隐私与权限说明

    1. 麦克风权限（仅实时电平）
       MicDock 仅在菜单栏弹窗展开时通过 CoreAudio IOProc 读取输入缓冲的 RMS / Peak 电平用于绘制 24 段音量条；弹窗关闭后立即停止采集，绝不录制、保存或上传任何音频。

    2. 蓝牙权限（已配对设备列表）
       MicDock 通过 IOBluetooth 读取系统已配对的蓝牙音频设备，用于在弹窗和设置页展示离线设备并提供一键连接/断开，不会执行后台广播扫描。

    3. 本地配置存储
       设备优先级、别名、自定义图标、隐藏名单、App 规则和切换日志全部保存在本地 UserDefaults 中。

    4. 零网络遥测
       MicDock 不包含任何统计分析、崩溃上报或广告 SDK，也不连接任何第三方中转服务器。
    """

    private static let mitLicenseText = """
    MIT License

    Copyright (c) 2027 zxfccmm4 (Steve)

    Permission is hereby granted, free of charge, to any person obtaining a copy
    of this software and associated documentation files (the "Software"), to deal
    in the Software without restriction, including without limitation the rights
    to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
    copies of the Software, and to permit persons to whom the Software is
    furnished to do so, subject to the following conditions:

    The above copyright notice and this permission notice shall be included in all
    copies or substantial portions of the Software.

    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
    IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
    FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
    AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
    LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
    OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
    SOFTWARE.
    """

    private static let iconCreditsText = """
    MicDock 图标与第三方资源致谢

    • 应用图标（AppIcon）
      定制 macOS 26 Liquid Glass 磨砂钛金属电容话筒图标。

    • 菜单栏图标族（Menu*.imageset）
      为 MicDock 18×18pt 统一光学粗细重新绘制的纯矢量模板图标。

    • 全彩实体设备产品图（Real*.imageset）
      - Apple Device Images CDN（appleid.cdn-apple.com / statici.icloud.com）
        MacBook Pro、Mac Studio、iPhone 16 Pro、iPhone Air、iPad Pro、AirPods 4 / Pro / Max、HomePod mini
      - Philips Official Consumer CDN（images.philips.com）
        Philips TAB6305 2.1 条形音箱与低音炮实拍抠图
      - Icons8 3D Fluency & Fluency（img.icons8.com）
        电容话筒、3.5mm 音频线、蓝牙耳麦、蓝牙徽标、USB 接口、音频波形、音箱
      - Microsoft Fluent UI Emoji 3D（MIT License）
        headphone_3d.png、studio_microphone_3d.png

    • 社交与开源品牌图标（Brand*.imageset）
      - Simple Icons（X / Twitter、GitHub、Apple、Open Source Initiative）
      - Vector Logo Zone / Gilbarbara Logos（Telegram、Swift）
      - Icons8 Apple Mail 官方彩色图标

    • 界面辅助图标（Icon*.imageset）
      - Solar Icons（CC BY 4.0）
      - Material Symbols / Material Design Icons（Apache 2.0）
      - MingCute / Tabler / IconPark / Remix Icon（MIT / Apache 2.0）

    注：Apple、Philips、X、Telegram、GitHub 等商标及产品图片权利归各自权利人所有。
    """
}
