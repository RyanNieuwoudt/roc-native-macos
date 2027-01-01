import AppKit
import HostCore

/// The header of a list to which the app gave a background. Draws the background
/// directly with AppKit's header cell titles, sort indicators, and dividers so
/// light, dark, Increase Contrast, translucent, and inactive states stay clean
/// without blend-mode cancellation.
@MainActor
final class ColumnHeader: NSTableHeaderView {
    private var displayObserver: DisplayOptionsObserver?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            if displayObserver == nil {
                displayObserver = DisplayOptionsObserver { [weak self] in self?.needsDisplay = true }
            }
        } else {
            displayObserver = nil
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let table = tableView, let context = NSGraphicsContext.current,
              table.backgroundColor.alphaComponent > 0.001 else {
            return super.draw(dirtyRect)
        }
        let increaseContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        let isInactive = window.map { !$0.isKeyWindow && !$0.isMainWindow } ?? false
        let dividerColor: NSColor = increaseContrast
            ? .labelColor.withAlphaComponent(0.55)
            : .separatorColor

        context.saveGraphicsState()
        defer { context.restoreGraphicsState() }

        table.backgroundColor.setFill()
        context.cgContext.fill(dirtyRect)

        let sortedKey = table.sortDescriptors.first?.key
        let sortedAscending = table.sortDescriptors.first?.ascending ?? true
        let isRTL = userInterfaceLayoutDirection == .rightToLeft
        var drewPrevious = false

        for (index, column) in table.tableColumns.enumerated() {
            guard !column.isHidden else { continue }
            var rect = headerRect(ofColumn: index)
            guard rect.width > 0 else { continue }
            if index == draggedColumn { rect = rect.offsetBy(dx: draggedDistance, dy: 0) }
            if rect.maxX > dirtyRect.minX && rect.minX < dirtyRect.maxX && rect.maxY > dirtyRect.minY && rect.minY < dirtyRect.maxY {
                if drewPrevious {
                    let x = isRTL ? rect.maxX - 1 : rect.minX
                    let inset: CGFloat = 4
                    let divider = NSRect(x: x, y: bounds.minY + inset, width: 1, height: max(0, bounds.height - inset * 2))
                    dividerColor.withAlphaComponent(dividerColor.alphaComponent * (increaseContrast ? 1 : 0.7)).setFill()
                    context.cgContext.fill(divider)
                }
                context.saveGraphicsState()
                context.cgContext.clip(to: rect)
                if isInactive {
                    context.cgContext.setAlpha(0.85)
                    context.cgContext.beginTransparencyLayer(auxiliaryInfo: nil)
                }
                let cell = column.headerCell
                cell.drawInterior(withFrame: rect, in: self)
                if let sortedKey, let prototype = column.sortDescriptorPrototype, prototype.key == sortedKey {
                    cell.drawSortIndicator(withFrame: rect, in: self, ascending: sortedAscending, priority: 0)
                }
                if isInactive { context.cgContext.endTransparencyLayer() }
                context.restoreGraphicsState()
            }
            drewPrevious = true
        }

        let bottomY = isFlipped ? bounds.maxY - 1 : bounds.minY
        let bottomLine = NSRect(x: dirtyRect.minX, y: bottomY, width: dirtyRect.width, height: 1)
        dividerColor.setFill()
        context.cgContext.fill(bottomLine)
    }
}
