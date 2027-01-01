import AppKit
import HostCore

/// The shape behind a selected row or tile.
@MainActor
enum SelectionShape: Equatable {
    case automatic, square, pill, rounded(CGFloat)

    init(word: String?) {
        switch word ?? "automatic" {
        case "automatic": self = .automatic
        case "square": self = .square
        case "pill": self = .pill
        case let other where other.hasPrefix("rounded:"): self = .rounded(Host.points(String(other.dropFirst("rounded:".count)), "selection shape"))
        case let other: fatal("selection shape \(other) is not automatic, square, pill or rounded")
        }
    }

    /// The radius of the corners, or nil for the usual shape of the element.
    func radius(in size: NSSize) -> CGFloat? {
        let most = min(size.width, size.height) / 2
        return switch self {
        case .automatic: nil
        case .square: 0
        case .pill: min(most, 18)
        case .rounded(let radius): min(most, radius)
        }
    }
}

/// A row whose selection has the colour or the shape that the app gave the list, or that goes
/// with the background that it gave. AppKit draws the shape that is not the app's, which differs
/// between the styles and between neighbours that are selected too. Only the colour is replaced.
@MainActor
final class TintedRowView: NSTableRowView {
    /// Without the keyboard focus, or in an inactive window, a selection is a shade of what is
    /// behind it. AppKit's own is one grey, which stands out on a ground in a colour. The text on it
    /// has as much contrast as on AppKit's, or nearly so.
    static var quiet: NSColor {
        NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
            ? .unemphasizedSelectedContentBackgroundColor : .labelColor.withAlphaComponent(0.1)
    }

    private let tint: NSColor?, shape: SelectionShape, hasGround: Bool
    private var displayObserver: DisplayOptionsObserver?

    /// Lays the row out again once it is in sight.
    weak var pool: RowViewPool?

    init(tint: NSColor?, shape: SelectionShape, hasGround: Bool) {
        self.tint = tint
        self.shape = shape
        self.hasGround = hasGround
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { fatal("TintedRowView is not archived") }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            if displayObserver == nil {
                displayObserver = DisplayOptionsObserver { [weak self] in self?.displayOptionsChanged() }
            }
        } else {
            displayObserver = nil
        }
    }

    private func displayOptionsChanged() {
        needsDisplay = true
        if let table = superview as? any RowTable {
            table.colorLines()
            table.needsDisplay = true
        } else {
            superview?.needsDisplay = true
        }
    }

    /// The line under a row begins at its text, and stops short of a selected neighbour. AppKit
    /// places it with the row, and does not do so again for a row view that draws its own selection.
    override var isNextRowSelected: Bool {
        didSet { if isNextRowSelected != oldValue { needsLayout = true } }
    }

    override func layout() {
        for cell in subviews { cell.layoutSubtreeIfNeeded() }
        super.layout()
        // AppKit gives the line no place in a row that it makes ahead of a scroll.
        if visibleRect.isEmpty, (superview as? any RowTable)?.hasRowLines == true { pool?.waitForSight(self) }
    }

    override func drawSeparator(in dirtyRect: NSRect) {
        if #available(macOS 26, *) { return super.drawSeparator(in: dirtyRect) }
        guard let table = superview as? any RowTable, table.hasRowLines else { return super.drawSeparator(in: dirtyRect) }
        guard !isSelected, !isNextRowSelected else { return }
        let leading = separatorLeading(in: table)
        let lineRect = NSRect(x: leading, y: bounds.maxY - 1, width: max(0, bounds.width - leading), height: 1)
        guard lineRect.maxY > dirtyRect.minY, lineRect.minY < dirtyRect.maxY,
              lineRect.maxX > dirtyRect.minX, lineRect.minX < dirtyRect.maxX else { return }
        if table.gridStyleMask.contains(.dashedHorizontalGridLineMask) {
            let path = NSBezierPath()
            path.setLineDash([2, 2], count: 2, phase: 0)
            path.lineWidth = 1
            let y = bounds.maxY - 0.5
            path.move(to: NSPoint(x: leading, y: y))
            path.line(to: NSPoint(x: bounds.maxX, y: y))
            table.gridColor.setStroke()
            path.stroke()
        } else {
            table.gridColor.setFill()
            NSBezierPath.fill(lineRect)
        }
    }

    private func separatorLeading(in table: any RowTable) -> CGFloat {
        guard table.headerView == nil, table.effectiveStyle == .inset || table.effectiveStyle == .sourceList else { return 0 }
        for subview in subviews {
            if let cell = subview as? NSTableCellView, let field = cell.textField {
                return max(0, field.convert(field.bounds, to: self).minX)
            }
        }
        return 0
    }

    override func drawSelection(in dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current else { return super.drawSelection(in: dirtyRect) }
        let own = ownColor
        guard shape == .automatic else {
            let fill = own.map(vibrantSelectionColor) ?? (isEmphasized ? .selectedContentBackgroundColor : .unemphasizedSelectedContentBackgroundColor)
            fill.setFill()
            return ownShape.fill()
        }
        guard let own else { return super.drawSelection(in: dirtyRect) }
        context.saveGraphicsState()
        defer { context.restoreGraphicsState() }
        if #available(macOS 26, *) {
            context.cgContext.beginTransparencyLayer(auxiliaryInfo: nil)
            super.drawSelection(in: dirtyRect)
            context.compositingOperation = .sourceIn
            context.cgContext.setFillColor(vibrantSelectionColor(own).cgColor)
            context.cgContext.fill(bounds)
            context.cgContext.endTransparencyLayer()
            return
        }
        // On macOS 15 dark mode `super.drawSelection` can be translucent, which attenuates `own`'s alpha via `.sourceIn`.
        // Capture its silhouette into an offscreen bitmap and normalize peak alpha to 255 before tinting.
        let scale = max(1, window?.backingScaleFactor ?? 1)
        let wide = Int((bounds.width * scale).rounded(.up)), high = Int((bounds.height * scale).rounded(.up))
        guard wide > 0, high > 0, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let mask = CGContext(data: nil, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: wide * 4,
                                   space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = mask.data else {
            context.cgContext.beginTransparencyLayer(auxiliaryInfo: nil)
            super.drawSelection(in: dirtyRect)
            context.compositingOperation = .sourceIn
            context.cgContext.setFillColor(own.cgColor)
            context.cgContext.fill(bounds)
            context.cgContext.endTransparencyLayer()
            return
        }
        mask.scaleBy(x: scale, y: scale)
        if isFlipped {
            mask.translateBy(x: 0, y: CGFloat(high) / scale)
            mask.scaleBy(x: 1, y: -1)
        }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: mask, flipped: isFlipped)
        super.drawSelection(in: dirtyRect)
        NSGraphicsContext.restoreGraphicsState()
        let pixels = UnsafeMutableBufferPointer(start: data.assumingMemoryBound(to: UInt8.self), count: wide * high * 4)
        var peak: UInt8 = 0
        for at in stride(from: 3, to: pixels.count, by: 4) where pixels[at] > peak { peak = pixels[at] }
        guard peak > 0 else { return }
        if peak < 255 {
            let factor = 255.0 / Double(peak)
            for at in stride(from: 3, to: pixels.count, by: 4) where pixels[at] > 0 {
                let alpha = UInt8(min(255, (Double(pixels[at]) * factor).rounded()))
                pixels[at - 3] = alpha
                pixels[at - 2] = alpha
                pixels[at - 1] = alpha
                pixels[at] = alpha
            }
        }
        guard let image = mask.makeImage() else { return }
        let size = NSSize(width: CGFloat(wide) / scale, height: CGFloat(high) / scale)
        context.cgContext.beginTransparencyLayer(auxiliaryInfo: nil)
        NSImage(cgImage: image, size: size).draw(in: NSRect(origin: bounds.origin, size: size), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        context.compositingOperation = .sourceIn
        context.cgContext.setFillColor(own.cgColor)
        context.cgContext.fill(bounds)
        context.cgContext.endTransparencyLayer()
    }

    /// Preserves gentle translucency on macOS 26 when vibrancy is expected, while
    /// keeping Increase Contrast, Reduce Transparency, and WCAG 4.5:1 contrast solid.
    private func vibrantSelectionColor(_ solid: NSColor) -> NSColor {
        guard #available(macOS 26, *),
              isEmphasized,
              !NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency,
              solid.alphaComponent >= 1 else { return solid }
        if effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua {
            return solid.withAlphaComponent(0.88)
        }
        guard let rgb = solid.usingColorSpace(.sRGB) else { return solid }
        func linear(_ c: CGFloat) -> CGFloat { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let lum = 0.2126 * linear(rgb.redComponent) + 0.7152 * linear(rgb.greenComponent) + 0.0722 * linear(rgb.blueComponent)
        let maxLum: CGFloat = 1.05 / 4.5 - 0.05
        let minAlpha = (1 - maxLum) / max(0.001, 1 - lum)
        return solid.withAlphaComponent(max(0.88, min(1, minAlpha)))
    }

    /// The colour of the selection, or nil for AppKit's.
    private var ownColor: NSColor? {
        guard isEmphasized else {
            guard tint != nil || hasGround else { return nil }
            var resolved = NSColor.clear
            effectiveAppearance.performAsCurrentDrawingAppearance { resolved = Self.quiet }
            return resolved
        }
        let contrast: CGFloat = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast ? 7 : 4.5
        return tint.map { Self.shade(of: $0, in: effectiveAppearance, contrast: contrast) }
    }

    /// As wide as AppKit's selection in the style of the list.
    private var ownShape: NSBezierPath {
        let style = (superview as? NSTableView)?.effectiveStyle
        let area = bounds.insetBy(dx: style == .inset || style == .sourceList ? 10 : 0, dy: 0)
        let radius = shape.radius(in: area.size) ?? 0
        return NSBezierPath(roundedRect: area, xRadius: radius, yRadius: radius)
    }

    /// The tint, or a darker one to which AppKit's white text has this contrast.
    static func shade(of tint: NSColor, in appearance: NSAppearance, contrast: CGFloat) -> NSColor {
        var parts: [CGFloat] = [0, 0, 0]
        appearance.performAsCurrentDrawingAppearance {
            guard let color = tint.usingColorSpace(.sRGB) else { fatal("A tint has no colour in sRGB") }
            parts = [color.redComponent, color.greenComponent, color.blueComponent]
        }
        // The lightest surface with this contrast to white, by WCAG 2.
        let most = 1.05 / contrast - 0.05
        let linear = parts.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        let luminance = 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
        let scale = min(1, most / max(luminance, most))
        let shown = scale == 1 ? parts : linear.map { value in
            let part = value * scale
            return part <= 0.0031308 ? part * 12.92 : 1.055 * pow(part, 1 / 2.4) - 0.055
        }
        return NSColor(srgbRed: shown[0], green: shown[1], blue: shown[2], alpha: 1)
    }
}
