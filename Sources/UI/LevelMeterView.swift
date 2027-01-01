import AppKit

/// Liquid Glass capsule-segmented real-time input level meter with smooth peak hold.
final class LevelMeterView: NSView {
    private let segmentCount = 24
    private var level: Float = 0
    private var peak: Float = 0
    private var isMuted: Bool = false

    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: 10)
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        setContentHuggingPriority(.defaultLow, for: .horizontal)
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(level: Float, peak: Float, isMuted: Bool) {
        let clampedLevel = max(0, min(1, level))
        let clampedPeak = max(0, min(1, peak))
        if abs(clampedLevel - self.level) < 0.004 &&
            abs(clampedPeak - self.peak) < 0.004 &&
            isMuted == self.isMuted {
            return
        }
        self.level = clampedLevel
        self.peak = clampedPeak
        self.isMuted = isMuted
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard bounds.width > 12, let ctx = NSGraphicsContext.current?.cgContext else { return }

        let gap: CGFloat = 3.0
        let totalGap = gap * CGFloat(segmentCount - 1)
        let segWidth = max(2.5, (bounds.width - totalGap) / CGFloat(segmentCount))
        let segHeight = min(8.0, bounds.height)
        let originY = (bounds.height - segHeight) / 2.0
        let activeCount = isMuted ? 0 : Int(round(level * Float(segmentCount)))
        let peakIndex = isMuted ? -1 : min(segmentCount - 1, Int(round(peak * Float(segmentCount))) - 1)

        let inactiveColor = NSColor.labelColor.withAlphaComponent(isMuted ? 0.07 : 0.14).cgColor

        for i in 0..<segmentCount {
            let x = CGFloat(i) * (segWidth + gap)
            let rect = CGRect(x: x, y: originY, width: segWidth, height: segHeight)
            let path = CGPath(roundedRect: rect, cornerWidth: segHeight / 2, cornerHeight: segHeight / 2, transform: nil)

            let color: CGColor
            if i < activeCount {
                color = Self.segmentColor(at: Float(i) / Float(max(1, segmentCount - 1)), alpha: 0.96).cgColor
            } else if i == peakIndex && peak > 0.05 {
                color = Self.segmentColor(at: Float(i) / Float(max(1, segmentCount - 1)), alpha: 0.72).cgColor
            } else {
                color = inactiveColor
            }

            ctx.setFillColor(color)
            ctx.addPath(path)
            ctx.fillPath()
        }
    }

    private static func segmentColor(at ratio: Float, alpha: CGFloat) -> NSColor {
        if ratio < 0.62 {
            let t = CGFloat(ratio / 0.62)
            return NSColor(
                calibratedRed: 0.16 + 0.10 * t,
                green: 0.82 - 0.04 * t,
                blue: 0.56 + 0.34 * t,
                alpha: alpha
            )
        } else if ratio < 0.84 {
            let t = CGFloat((ratio - 0.62) / 0.22)
            return NSColor(
                calibratedRed: 0.96,
                green: 0.78 - 0.18 * t,
                blue: 0.20,
                alpha: alpha
            )
        } else {
            return NSColor(calibratedRed: 0.98, green: 0.34, blue: 0.30, alpha: alpha)
        }
    }
}
