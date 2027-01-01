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
        tintColor: NSColor? = nil,
        interactive: Bool = false
    ) -> NSGlassEffectView {
        let glass = NSGlassEffectView()
        glass.translatesAutoresizingMaskIntoConstraints = false
        glass.style = style
        glass.cornerRadius = cornerRadius
        glass.tintColor = tintColor
        if #available(macOS 27.0, *) {
            glass.effectIsInteractive = interactive
        }
        return glass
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

    /// Pins a content view strictly inside its NSGlassEffectView parent so card width never collapses.
    static func embed(_ content: NSView, in card: NSGlassEffectView) {
        content.translatesAutoresizingMaskIntoConstraints = false
        card.contentView = content
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            content.topAnchor.constraint(equalTo: card.topAnchor),
            content.bottomAnchor.constraint(equalTo: card.bottomAnchor)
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
