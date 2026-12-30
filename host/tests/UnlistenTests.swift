import AppKit
@testable import HostCore
@testable import HostDrawing
@testable import HostTestSupport
@testable import RocHost

@MainActor
enum UnlistenTests {
    private static func batch(_ parts: [UInt8]...) -> [UInt8] {
        var bytes: [UInt8] = [0]
        for part in parts { bytes.append(contentsOf: part) }
        return bytes
    }

    private static func listen(_ id: UInt32, type: String, handler: UInt32, kind: UInt8 = 0, policies: UInt32 = 0) -> [UInt8] {
        var bytes: [UInt8] = [11]
        Wire.putU32(&bytes, id)
        Wire.putU32(&bytes, handler)
        Wire.putStr(&bytes, type)
        bytes.append(kind)
        Wire.putU32(&bytes, policies)
        return bytes
    }

    private static func unlisten(_ id: UInt32, type: String) -> [UInt8] {
        var bytes: [UInt8] = [38]
        Wire.putU32(&bytes, id)
        Wire.putStr(&bytes, type)
        return bytes
    }

    static let cases: [Case] = [
        Case("UnlistenTests.clickDropsListenerAndQueuedEventKeepsFocus") { try clickDropsListenerAndQueuedEventKeepsFocus() },
        Case("UnlistenTests.shortcutUnregistersAndClearsProblems") { try shortcutUnregistersAndClearsProblems() },
        Case("UnlistenTests.hoverClearsTracking") { try hoverClearsTracking() },
        Case("UnlistenTests.closeRequestRestoresDefaultClose") { try closeRequestRestoresDefaultClose() },
        Case("UnlistenTests.surfaceListenersAndPostMountSize") { try surfaceListenersAndPostMountSize() },
    ]

    private static func clickDropsListenerAndQueuedEventKeepsFocus() throws {
        try AlertTests.withHost { host in
            host.apply(batch(AlertTests.elem("ui-button", 2, in: 0),
                             AlertTests.attr("label", "Go", at: 2),
                             listen(2, type: "click", handler: 10),
                             listen(2, type: "custom", handler: 11)))
            let node = host.node(2)
            let view = try require(node.view, "The button has no view.")
            host.primaryWindow.window.makeFirstResponder(view)
            try check(host.primaryWindow.window.firstResponder === view, "The button did not gain focus.")

            host.turnQueue.enqueue(QueuedEvent(node: 2, handler: 10, payload: []))
            host.turnQueue.enqueue(QueuedEvent(node: 2, handler: 11, payload: [1]))

            // Removing an absent listener is a no-op.
            host.apply([0] + unlisten(2, type: "missing"))
            try check(node.listeners["click"]?.handler == 10, "Removing a missing listener changed click.")

            host.apply([0] + unlisten(2, type: "click"))
            try check(node.listeners["click"] == nil, "UNLISTEN left the click listener.")
            try check(node.listeners["custom"]?.handler == 11, "UNLISTEN removed an unrelated listener.")
            try check(host.nodes[2] === node, "UNLISTEN removed the node.")
            try check(host.primaryWindow.window.firstResponder === view, "UNLISTEN dropped focus.")
            try check(host.primaryWindow.work.inputIgnored == 1,
                      "Expected 1 ignored input for queued click, got \(host.primaryWindow.work.inputIgnored).")
            let remaining = host.turnQueue.queued
            try check(remaining.count == 1 && remaining[0].handler == 11,
                      "Expected only handler 11 to remain queued, got \(remaining.map(\.handler)).")
        }
    }

    private static func shortcutUnregistersAndClearsProblems() throws {
        try AlertTests.withHost { host in
            let savedMenu = NSApp.mainMenu
            defer { NSApp.mainMenu = savedMenu }
            Menus.buildStandardBar(delegate: AppDelegate(spec: nil, reloadMode: nil))

            // Standard menu item "Hide" populates shortcutProblems.
            host.apply(batch(AlertTests.elem("ui-shortcut", 3, in: 0),
                             AlertTests.attr("keymap-down", "pa----P1:h", at: 3),
                             listen(3, type: "keydown", handler: 20, kind: 4, policies: 16)))
            let shortcut = host.node(3)
            try check(host.documentKeys.contains(shortcut), "Shortcut was not registered.")
            try check(!host.shortcutProblems.isEmpty, "Expected a shortcut problem for cmd+h.")
            try check(!host.primaryWindow.shortcuts.isEmpty, "Shortcut chord was not indexed.")

            host.apply(batch(unlisten(3, type: "keydown")))
            try check(!host.documentKeys.contains(shortcut), "UNLISTEN left shortcut registered.")
            try check(host.shortcutProblems.isEmpty, "UNLISTEN left shortcutProblems.")
            try check(host.shadowedShortcuts.isEmpty, "UNLISTEN left shadowedShortcuts.")
            try check(host.primaryWindow.shortcuts.isEmpty, "UNLISTEN left indexed chords.")

            // App menu item populates shadowedShortcuts.
            host.apply(batch(AlertTests.elem("ui-menu-bar", 10, in: 0),
                             AlertTests.elem("ui-menu", 11, in: 10),
                             AlertTests.attr("title", "Commands", at: 11),
                             AlertTests.elem("ui-menu-item", 12, in: 11),
                             AlertTests.attr("title", "Find", at: 12),
                             AlertTests.attr("keymap-down", "pa----P1:u", at: 12),
                             AlertTests.elem("ui-shortcut", 13, in: 0),
                             AlertTests.attr("keymap-down", "pa----P1:u", at: 13),
                             listen(13, type: "keydown", handler: 23, kind: 4, policies: 16)))
            try check(!host.shadowedShortcuts.isEmpty, "Expected shadowedShortcuts for cmd+u.")
            host.apply(batch(unlisten(13, type: "keydown")))
            try check(host.shadowedShortcuts.isEmpty, "UNLISTEN left shadowedShortcuts for cmd+u.")

            // Removing keydown while keyup remains keeps the shortcut registered with only keyup chords.
            host.apply(batch(AlertTests.elem("ui-shortcut", 4, in: 0),
                             AlertTests.attr("keymap-down", "pa----P1:j", at: 4),
                             AlertTests.attr("keymap-up", "pa----P1:k", at: 4),
                             listen(4, type: "keydown", handler: 21, kind: 4, policies: 16),
                             listen(4, type: "keyup", handler: 22, kind: 4, policies: 16)))
            let both = host.node(4)
            let downChord = Keymap.Chord.key("j", modifiers: KeyModifiers.command.rawValue, down: true)
            let upChord = Keymap.Chord.key("k", modifiers: KeyModifiers.command.rawValue, down: false)
            try check(!host.primaryWindow.shortcuts.all(of: [downChord]).isEmpty, "keydown chord was not indexed.")
            try check(!host.primaryWindow.shortcuts.all(of: [upChord]).isEmpty, "keyup chord was not indexed.")

            host.apply(batch(unlisten(4, type: "keydown")))
            try check(host.documentKeys.contains(both), "Removing keydown unregistered shortcut with keyup.")
            try check(host.primaryWindow.shortcuts.all(of: [downChord]).isEmpty, "keydown chord stayed indexed.")
            try check(!host.primaryWindow.shortcuts.all(of: [upChord]).isEmpty, "keyup chord was dropped.")
        }
    }

    private static func hoverClearsTracking() throws {
        try AlertTests.withHost { host in
            host.apply(batch(AlertTests.elem("ui-hover", 5, in: 0),
                             listen(5, type: "hover", handler: 30),
                             AlertTests.elem("ui-button", 6, in: 5),
                             AlertTests.attr("label", "Box", at: 6)))
            let node = host.node(5)
            host.primaryWindow.hover([node], time: 0)
            try check(host.primaryWindow.hovered.contains { $0 === node }, "Node was not tracked as hovered.")
            AlertTests.events.removeAll()

            host.apply([0] + unlisten(5, type: "hover"))
            try check(!host.primaryWindow.hovered.contains { $0 === node }, "UNLISTEN left node in hovered.")
            host.primaryWindow.pointerLeft()
            try check(AlertTests.events.isEmpty, "Expected no leave event after UNLISTEN hover.")
        }
    }

    private static func closeRequestRestoresDefaultClose() throws {
        try AlertTests.withHost { host in
            host.apply([0] + AlertTests.elem("ui-window", 7, in: 0)
                       + listen(7, type: "close-request", handler: 40))
            let window = host.primaryWindow.window
            try check(!host.shouldClose(window), "close-request listener should intercept close.")
            try check(AlertTests.events.contains { $0.handler == 40 }, "close-request did not dispatch.")

            host.apply([0] + unlisten(7, type: "close-request"))
            try check(host.shouldClose(window), "UNLISTEN close-request did not restore default close.")
        }
    }

    private static func surfaceListenersAndPostMountSize() throws {
        try AlertTests.withHost { host in
            host.apply(batch(AlertTests.elem("ui-surface", 8, in: 0),
                             listen(8, type: "surface-hover", handler: 50),
                             listen(8, type: "surface-pointer", handler: 51)))
            let node = host.node(8)
            let surface = try require(node.view as? DrawingSurface, "Missing drawing surface.")
            surface.setFrameSize(NSSize(width: 120, height: 80))
            surface.pointerIs(at: NSPoint(x: 10, y: 10))
            host.primaryWindow.hover([node], time: 0)
            let down = try require(NSEvent.mouseEvent(with: .leftMouseDown, location: NSPoint(x: 10, y: 10),
                                                      modifierFlags: [], timestamp: 0,
                                                      windowNumber: host.primaryWindow.window.windowNumber,
                                                      context: nil, eventNumber: 0, clickCount: 1, pressure: 1),
                                   "AppKit made no mouse event.")
            surface.mouseDown(with: down)
            try check(surface.pointerPlace != nil, "Surface hover place was not recorded.")
            AlertTests.events.removeAll()

            host.apply([0] + unlisten(8, type: "surface-hover") + unlisten(8, type: "surface-pointer"))
            try check(surface.pointerPlace == nil, "UNLISTEN surface-hover left pointerPlace.")
            try check(!host.primaryWindow.hovered.contains { $0 === node }, "UNLISTEN surface-hover left hovered.")
            let up = try require(NSEvent.mouseEvent(with: .leftMouseUp, location: NSPoint(x: 10, y: 10),
                                                    modifierFlags: [], timestamp: 0,
                                                    windowNumber: host.primaryWindow.window.windowNumber,
                                                    context: nil, eventNumber: 0, clickCount: 1, pressure: 0),
                                 "AppKit made no mouseUp event.")
            surface.mouseUp(with: up)
            try check(AlertTests.events.isEmpty, "Unexpected surface events after UNLISTEN: \(AlertTests.events).")

            // Adding "size" post-mount on an already-sized surface reports its initial size.
            host.apply([0] + listen(8, type: "size", handler: 52, kind: 7, policies: 8))
            try MainLoop.wait { host.pending.posted == 0 }
            try check(AlertTests.events.contains { $0.handler == 52 },
                      "Post-mount size listener did not report initial size.")
        }
    }
}
