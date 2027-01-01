import AppKit
import HostCore

/// `ui-form-grid`: rows of cells in shared columns. The layout rules place
/// the cells, so the view only holds them, in reading order.
@MainActor
final class GridBox: NSView {
    fileprivate(set) var numberOfRows = 0
    fileprivate(set) var columns: [String] = []

    nonisolated override var isFlipped: Bool { true }

    init() {
        super.init(frame: .zero)
        // A control's shadow lies outside its frame.
        clipsToBounds = false
    }

    override func accessibilityLabel() -> String? {
        if let label = super.accessibilityLabel(), !label.isEmpty { return label }
        return (menu as? LocalMenu)?.contents?()
    }

    required init?(coder: NSCoder) { fatal("GridBox is not archived") }
}

extension Host {
    func arrangeGrid(_ grid: GridBox, _ owner: Node) {
        guard let item = owner.item else { return }
        let word = owner.attrs["columns"] ?? "trailing leading"
        let columns = word.isEmpty ? [] : word.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        guard !columns.isEmpty else { fatal("ui-form-grid: columns must not be empty") }
        var rule = LayoutGrid()
        rule.columns = columns.map { word in
            switch word {
            case "leading": .start
            case "center": .center
            case "trailing": .end
            case "fill": .fill
            default: fatal("ui-form-grid: unknown column placement \(word)")
            }
        }
        rule.across = Double(Host.points(owner.attrs["column-spacing"] ?? "8", "form grid column-spacing"))
        rule.down = Double(Host.points(owner.attrs["row-spacing"] ?? "8", "form grid row-spacing"))
        switch owner.attrs["baseline"] ?? "first-baseline" {
        case "first-baseline": rule.baseline = .first
        case "last-baseline": rule.baseline = .last
        case "unaligned": rule.baseline = .none
        case let word: fatal("ui-form-grid: unknown baseline \(word)")
        }
        var children: [(view: NSView, item: LayoutItem)] = []
        for row in owner.children {
            guard let name = row.layoutName else { continue }
            guard name == "ui-form-row" else { fatal("ui-form-grid: expected a ui-form-row child, got \(name)") }
            let cells = row.children.filter(\.isLayoutSlot)
            guard cells.count <= columns.count else {
                fatal("ui-form-grid: row has \(cells.count) cells for \(columns.count) columns")
            }
            var column0: (node: Node, view: NSView)?
            var column1: (node: Node, view: NSView)?
            for (column, cell) in cells.enumerated() {
                guard let child = layoutChild(cell) else { continue }
                children.append(child)
                if column == 0 { column0 = (cell, child.view) }
                else if column == 1 { column1 = (cell, child.view) }
                rule.cells.append(.init(row: rule.rows, column: column, spans: column == cells.count - 1 && cells.count < columns.count))
            }
            if let column0, let column1 {
                linkGridRowTitle(labelNode: column0.node, labelView: column0.view, controlNode: column1.node)
            }
            rule.rows += 1
        }
        if grid.numberOfRows != rule.rows { controlWindow(of: owner).loopDirty = true }
        grid.numberOfRows = rule.rows
        grid.columns = columns
        item.content = .container(rule)
        hold(children, in: grid, of: item)
    }

    private func linkGridRowTitle(labelNode: Node, labelView: NSView, controlNode: Node) {
        guard labelNode.name == "ui-text",
              let label = labelView as? Label,
              !(label is EditableLabel),
              controlNode.name != "ui-text",
              let control = controlNode.controlAccessibilityView,
              control !== label,
              control is NSControl || control is NSTextView || control is RadioGroup else { return }
        let cell = (control as? NSControl)?.cell
        guard control.accessibilityTitleUIElement() == nil,
              cell?.accessibilityTitleUIElement() == nil,
              control.accessibilityLabel()?.isEmpty != false,
              cell?.accessibilityLabel()?.isEmpty != false,
              control.accessibilityTitle()?.isEmpty != false,
              cell?.accessibilityTitle()?.isEmpty != false else { return }
        label.isControlTitle = true
        control.setAccessibilityTitleUIElement(label)
        cell?.setAccessibilityTitleUIElement(label)
    }
}
