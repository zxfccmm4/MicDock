import AppKit

enum Theme {
    static let popoverWidth: CGFloat = 372
    static let outerPadding: CGFloat = 12
    static let cardInnerPadding: CGFloat = 12
    static let cardCornerRadius: CGFloat = 16
    static let rowCornerRadius: CGFloat = 12

    static func accentColor(for category: DeviceCategory) -> NSColor {
        switch category {
        case .usbMic: return .systemBlue
        case .jack35: return .systemTeal
        case .airpods: return .systemIndigo
        case .bluetoothHeadset: return .systemPurple
        case .bluetoothSpeaker: return .systemPink
        case .bluetoothDevice: return .systemIndigo
        case .builtInMic: return .systemSlate
        case .continuity: return .systemCyan
        case .virtual: return .systemOrange
        case .other: return .secondaryLabelColor
        }
    }

    static func makeGlassCard(
        style: NSGlassEffectView.Style = .regular,
        cornerRadius: CGFloat = cardCornerRadius,
        tintColor: NSColor? = nil
    ) -> NSGlassEffectView {
        let glass = NSGlassEffectView()
        glass.translatesAutoresizingMaskIntoConstraints = false
        glass.style = style
        glass.cornerRadius = cornerRadius
        glass.tintColor = tintColor
        return glass
    }

    /// Native macOS 26 System Settings grouped surface card (clean tonal fill + hairline border,
    /// zero glass-on-glass bevel artifacts around rows or dividers).
    static func makeSettingsCard(cornerRadius: CGFloat = 14) -> NSView {
        SettingsSurfaceCardView(cornerRadius: cornerRadius)
    }

    /// Configures an NSSegmentedControl to render the native macOS 26/27 frosted Liquid Glass
    /// capsule tab picker style consistently inside both NSToolbar and popover/window content.
    /// Applies macOS 27's `role = .tabs` dynamically so builds stay compatible with Xcode 26 SDK.
    static func applyTabPickerStyle(
        to control: NSSegmentedControl,
        size: NSControl.ControlSize = .large,
        inToolbar: Bool = false
    ) {
        control.controlSize = size
        control.segmentStyle = .automatic
        control.borderShape = .capsule
        control.selectedSegmentBezelColor = nil

        let setRoleSelector = NSSelectorFromString("setRole:")
        if control.responds(to: setRoleSelector) {
            // NSSegmentedControl.Role.tabs == 1
            control.setValue(1, forKey: "role")
        } else if !inToolbar {
            control.selectedSegmentBezelColor = .controlColor
        }
    }

    static func makeGlassButton(
        imageName: String,
        tooltip: String,
        diameter: CGFloat = 30,
        tintColor: NSColor? = nil,
        target: AnyObject?,
        action: Selector
    ) -> NSButton {
        let button = NSButton(frame: NSRect(x: 0, y: 0, width: diameter, height: diameter))
        button.translatesAutoresizingMaskIntoConstraints = false
        button.isBordered = true
        button.bezelStyle = .glass
        button.borderShape = .circle
        button.imagePosition = .imageOnly
        button.imageScaling = .scaleProportionallyDown
        button.image = NSImage(named: imageName)
        button.toolTip = tooltip
        button.target = target
        button.action = action
        if let tintColor {
            button.bezelColor = tintColor
        }
        NSLayoutConstraint.activate([
            button.widthAnchor.constraint(equalToConstant: diameter),
            button.heightAnchor.constraint(equalToConstant: diameter)
        ])
        return button
    }

    static func makeCapsuleGlassButton(
        title: String,
        minWidth: CGFloat? = nil,
        tintColor: NSColor? = nil,
        target: AnyObject?,
        action: Selector
    ) -> NSButton {
        let button = NSButton(title: title, target: target, action: action)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.bezelStyle = .glass
        button.borderShape = .capsule
        button.font = .systemFont(ofSize: 11, weight: .medium)
        button.controlSize = .small
        if let tintColor {
            button.bezelColor = tintColor
        }
        if let minWidth {
            button.widthAnchor.constraint(greaterThanOrEqualToConstant: minWidth).isActive = true
        }
        return button
    }

    static func makeDeviceBadge(
        for category: DeviceCategory,
        assetName: String? = nil,
        size: CGFloat = 34,
        iconSize: CGFloat = 18
    ) -> NSView {
        let resolvedName = assetName ?? category.assetName
        let img = NSImage(named: resolvedName)
        let isRealProduct = !(img?.isTemplate ?? true)

        let container = NSView()
        container.translatesAutoresizingMaskIntoConstraints = false
        container.wantsLayer = true
        let accent = accentColor(for: category)
        container.layer?.cornerRadius = size * 0.30
        container.layer?.cornerCurve = .continuous

        if isRealProduct {
            container.layer?.backgroundColor = NSColor(name: nil) { appearance in
                appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                    ? NSColor(calibratedWhite: 1.0, alpha: 0.14)
                    : NSColor(calibratedWhite: 1.0, alpha: 0.72)
            }.cgColor
            container.layer?.borderWidth = 0.6
            container.layer?.borderColor = NSColor(name: nil) { appearance in
                appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                    ? NSColor(calibratedWhite: 1.0, alpha: 0.18)
                    : NSColor(calibratedWhite: 0.0, alpha: 0.08)
            }.cgColor
        } else {
            container.layer?.backgroundColor = accent.withAlphaComponent(0.18).cgColor
            container.layer?.borderWidth = 0.6
            container.layer?.borderColor = accent.withAlphaComponent(0.24).cgColor
        }

        let iv = NSImageView()
        iv.translatesAutoresizingMaskIntoConstraints = false
        iv.image = img
        if !isRealProduct {
            iv.contentTintColor = accent
        }
        iv.imageScaling = .scaleProportionallyUpOrDown
        container.addSubview(iv)

        let targetIconSize = isRealProduct ? max(iconSize, size - 6) : iconSize
        NSLayoutConstraint.activate([
            container.widthAnchor.constraint(equalToConstant: size),
            container.heightAnchor.constraint(equalToConstant: size),
            iv.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            iv.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            iv.widthAnchor.constraint(equalToConstant: targetIconSize),
            iv.heightAnchor.constraint(equalToConstant: targetIconSize)
        ])
        return container
    }

    static func makeBadgePill(text: String, textColor: NSColor, bgColor: NSColor) -> NSView {
        let pill = NSView()
        pill.translatesAutoresizingMaskIntoConstraints = false
        pill.wantsLayer = true
        pill.layer?.cornerRadius = 7
        pill.layer?.cornerCurve = .continuous
        pill.layer?.backgroundColor = bgColor.cgColor

        let label = NSTextField(labelWithString: text)
        label.translatesAutoresizingMaskIntoConstraints = false
        label.font = .monospacedDigitSystemFont(ofSize: 9.5, weight: .semibold)
        label.textColor = textColor
        pill.addSubview(label)

        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: 6),
            label.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -6),
            label.topAnchor.constraint(equalTo: pill.topAnchor, constant: 2),
            label.bottomAnchor.constraint(equalTo: pill.bottomAnchor, constant: -2)
        ])
        return pill
    }

    static func makeSectionHeader(_ title: String) -> NSTextField {
        let label = NSTextField(labelWithString: title)
        label.translatesAutoresizingMaskIntoConstraints = false
        label.font = .systemFont(ofSize: 11, weight: .semibold)
        label.textColor = .secondaryLabelColor
        label.setContentHuggingPriority(.required, for: .horizontal)
        return label
    }

    /// Pins a content view strictly inside an NSGlassEffectView or plain NSView card so width never collapses.
    static func embed(_ content: NSView, in container: NSView) {
        content.translatesAutoresizingMaskIntoConstraints = false
        if let glass = container as? NSGlassEffectView {
            glass.contentView = content
        } else {
            container.addSubview(content)
        }
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            content.topAnchor.constraint(equalTo: container.topAnchor),
            content.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
    }
}

extension NSColor {
    static var systemSlate: NSColor {
        NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(calibratedRed: 0.72, green: 0.78, blue: 0.86, alpha: 1.0)
                : NSColor(calibratedRed: 0.30, green: 0.36, blue: 0.45, alpha: 1.0)
        }
    }
}

/// Flipped NSView container so Auto Layout + NSScrollView document views align neatly at top.
final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

final class SettingsSurfaceCardView: NSView {
    private let cornerRadius: CGFloat

    init(cornerRadius: CGFloat = 14) {
        self.cornerRadius = cornerRadius
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.cornerRadius = cornerRadius
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 0.6
        updateAppearance()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateAppearance()
    }

    private func updateAppearance() {
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        layer?.backgroundColor = (
            isDark
                ? NSColor(calibratedWhite: 1.0, alpha: 0.055)
                : NSColor(calibratedWhite: 1.0, alpha: 0.72)
        ).cgColor
        layer?.borderColor = (
            isDark
                ? NSColor(calibratedWhite: 1.0, alpha: 0.10)
                : NSColor(calibratedWhite: 0.0, alpha: 0.08)
        ).cgColor
    }
}
