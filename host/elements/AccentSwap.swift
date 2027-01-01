import AppKit

/// Draws determinate tinted progress indicators directly without per-frame bitmap
/// scraping, preserving wide-gamut colours (such as Display P3), Graphite, Reduce
/// Transparency, Increase Contrast, and inactive-window dimming.
@MainActor
enum AccentSwap {
    static func drawBar(tint: NSColor, in indicator: NSProgressIndicator, fraction: CGFloat) {
        let bounds = indicator.bounds
        guard bounds.width > 0, bounds.height > 0, let context = NSGraphicsContext.current else { return }
        let increaseContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        let reduceTransparency = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        let isDark = indicator.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let isActive = indicator.window.map { $0.isKeyWindow || $0.isMainWindow } ?? true

        let thickness: CGFloat = switch indicator.controlSize {
        case .mini: 3
        case .small: 5
        default: 6
        }
        let trackHeight = min(bounds.height, thickness)
        let trackRect = NSRect(x: bounds.minX, y: bounds.midY - trackHeight / 2, width: bounds.width, height: trackHeight)
        let radius = trackHeight / 2
        let trackPath = NSBezierPath(roundedRect: trackRect, xRadius: radius, yRadius: radius)

        context.saveGraphicsState()
        defer { context.restoreGraphicsState() }

        let trackColor: NSColor
        if reduceTransparency {
            if isDark {
                trackColor = NSColor(srgbRed: increaseContrast ? 0.16 : 0.22,
                                     green: increaseContrast ? 0.16 : 0.22,
                                     blue: increaseContrast ? 0.18 : 0.24, alpha: 1)
            } else {
                trackColor = NSColor(srgbRed: increaseContrast ? 0.80 : 0.88,
                                     green: increaseContrast ? 0.80 : 0.88,
                                     blue: increaseContrast ? 0.82 : 0.89, alpha: 1)
            }
        } else {
            trackColor = NSColor.labelColor.withAlphaComponent(increaseContrast ? 0.22 : (isDark ? 0.16 : 0.10))
        }
        trackColor.setFill()
        trackPath.fill()

        if fraction > 0 {
            let clamped = min(1, fraction)
            let fillWidth = min(trackRect.width, max(trackHeight, trackRect.width * clamped))
            let fillX = indicator.userInterfaceLayoutDirection == .rightToLeft ? trackRect.maxX - fillWidth : trackRect.minX
            let fillRect = NSRect(x: fillX, y: trackRect.minY, width: fillWidth, height: trackRect.height)
            context.saveGraphicsState()
            trackPath.addClip()
            (isActive ? tint : NSColor.systemGray).setFill()
            NSBezierPath(roundedRect: fillRect, xRadius: radius, yRadius: radius).fill()
            context.restoreGraphicsState()
        }

        if increaseContrast {
            let borderPath = NSBezierPath(roundedRect: trackRect.insetBy(dx: 0.5, dy: 0.5), xRadius: max(0, radius - 0.5), yRadius: max(0, radius - 0.5))
            borderPath.lineWidth = 1
            NSColor.secondaryLabelColor.setStroke()
            borderPath.stroke()
        }
    }

    static func drawRing(tint: NSColor, in indicator: NSProgressIndicator, fraction: CGFloat) {
        let bounds = indicator.bounds
        let side = min(bounds.width, bounds.height)
        guard side > 2, let context = NSGraphicsContext.current else { return }
        let increaseContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        let reduceTransparency = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        let isDark = indicator.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let isActive = indicator.window.map { $0.isKeyWindow || $0.isMainWindow } ?? true

        let lineWidth: CGFloat = max(1.5, min(3, side * 0.14))
        let radius = side / 2 - lineWidth / 2
        let center = NSPoint(x: bounds.midX, y: bounds.midY)

        context.saveGraphicsState()
        defer { context.restoreGraphicsState() }

        let trackColor: NSColor
        if reduceTransparency {
            trackColor = NSColor(white: isDark ? (increaseContrast ? 0.18 : 0.24) : (increaseContrast ? 0.78 : 0.88), alpha: 1)
        } else {
            trackColor = NSColor.labelColor.withAlphaComponent(increaseContrast ? 0.24 : (isDark ? 0.18 : 0.12))
        }
        let track = NSBezierPath()
        track.lineWidth = lineWidth
        track.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360, clockwise: false)
        trackColor.setStroke()
        track.stroke()

        guard fraction > 0 else { return }
        let startAngle: CGFloat = 90
        let sweep = min(1, fraction) * 360
        let endAngle = indicator.isFlipped ? startAngle + sweep : startAngle - sweep
        let arc = NSBezierPath()
        arc.lineWidth = lineWidth
        arc.lineCapStyle = .round
        arc.appendArc(withCenter: center, radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: !indicator.isFlipped)
        (isActive ? tint : NSColor.systemGray).setStroke()
        arc.stroke()
    }
}
