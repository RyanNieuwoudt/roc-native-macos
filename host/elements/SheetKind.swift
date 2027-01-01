import AppKit
import HostCore

@MainActor
final class SheetKind: ElementHandler, ElementKind {
    static let names = ["ui-sheet"]
    static let defaultPadding = "20 20 20 20"

    func isPaintOnly(_ attr: String) -> Bool { attr == "label" || attr == "resizable" }

    var ownsSeparateWindow: Bool { true }

    func layout(_ n: Node, _ item: LayoutItem) {
        if let host { item.content = .stack(host.stackRule(n, vertical: true, padding: Self.defaultPadding)) }
    }

    func mount(_ n: Node) {
        guard let host else { return }
        host.mountSheet(n)
    }

    func make(_ n: Node) -> NSView? {
        Stack(.vertical)
    }

    func unmount(_ n: Node, in window: WindowHost) { host?.lostEditSheetLeaves(n) }

    func shownNode(_ n: Node) -> Node? {
        return nil
    }

    func set(_ n: Node, _ name: String, _ value: String?) -> Bool {
        guard let host else { return false }
        guard let stack = n.view as? Stack else { return false }
        switch name {
        case "spacing", "padding", "align", "distribution":
            if let item = n.item {
                item.content = .stack(host.stackRule(n, vertical: stack.orientation == .vertical, padding: Self.defaultPadding))
                host.sizeChanged(n)
            }
        case "resizable":
            Self.applyResizable(n, value)
        default: return false
        }
        return true
    }

    static func applyResizable(_ n: Node, _ value: String?) {
        let resizable: Bool
        switch value ?? "false" {
        case "true": resizable = true
        case "false": resizable = false
        case let word: fatal("ui-sheet: unknown resizable \(word)")
        }
        guard let window = n.sheetWindow?.window else { return }
        if resizable { window.styleMask.insert(.resizable) }
        else { window.styleMask.remove(.resizable) }
    }

    func refresh(_ n: Node) {
        guard let host else { return }
        if let stack = n.view as? Stack { host.arrange(stack, n) }
    }
}
