// The page's single, viewless Dock declaration and its live presentation.

import AppKit
import HostCore

@MainActor
final class DockTile {
    private let screen: Settings.Screen
    private(set) var node: Node?
    private(set) var badge: String?
    private(set) var progress: TaskProgress = .idle
    private(set) var timer: Timer?
    private var view: DockTileView?
    private nonisolated(unsafe) var motionObserver: NSObjectProtocol?
    private nonisolated(unsafe) var motionCenter: NotificationCenter?

    init(screen: Settings.Screen) { self.screen = screen }

    deinit {
        if let motionObserver { motionCenter?.removeObserver(motionObserver) }
    }

    func mount(_ node: Node) {
        guard self.node == nil else { fatal("an app mounts at most one Ui.dock_tile") }
        self.node = node
        for (name, value) in node.attrs { decode(name, value) }
        display()
    }

    func setAttribute(_ name: String, _ value: String?) {
        let oldBadge = badge
        let oldProgress = progress
        decode(name, value)
        if oldBadge != badge || oldProgress != progress { display() }
    }

    private func decode(_ name: String, _ value: String?) {
        switch name {
        case "badge":
            let word = value ?? "none"
            if word == "none" {
                badge = nil
            } else {
                let prefix = "text:".utf8
                let bytes = word.utf8.dropFirst(prefix.count)
                guard word.utf8.starts(with: prefix), !bytes.isEmpty, !bytes.contains(0) else {
                    fatal("ui-dock-tile: invalid badge \(Host.quote(word))")
                }
                badge = String(decoding: bytes, as: UTF8.self)
            }
        case "progress":
            let word = value ?? "idle"
            guard let decoded = TaskProgress(dockWord: word) else {
                fatal("ui-dock-tile: invalid progress \(Host.quote(word))")
            }
            progress = decoded
        default:
            fatal("ui-dock-tile: unknown attribute \(Host.quote(name))")
        }
    }

    func unmount(_ node: Node) {
        if self.node === node { clear() }
    }

    func clear() {
        guard node != nil else { return }
        node = nil
        badge = nil
        progress = .idle
        stopTimer()
        stopObservingMotion()
        display()
    }

    private func display() {
        guard screen == .live else { return }
        let tile = NSApp.dockTile
        tile.badgeLabel = badge
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if progress != .indeterminate || reduceMotion {
            stopTimer()
        }
        switch progress {
        case .idle:
            stopObservingMotion()
            view?.animate(false)
            tile.contentView = nil
            view = nil
        case .indeterminate, .determinate:
            if progress == .indeterminate { observeMotion() } else { stopObservingMotion() }
            let icon = NSApp.applicationIconImage
            let content = view ?? DockTileView(icon: icon)
            content.setIcon(icon)
            content.update(progress)
            if view == nil { tile.contentView = content }
            view = content
            startTimerIfNeeded()
        }
        tile.display()
    }

    private func observeMotion() {
        guard screen == .live, motionObserver == nil else { return }
        let center = NSWorkspace.shared.notificationCenter
        motionCenter = center
        motionObserver = center.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.motionSettingsChanged() }
        }
    }

    private func stopObservingMotion() {
        if let motionObserver { motionCenter?.removeObserver(motionObserver) }
        motionObserver = nil
        motionCenter = nil
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func startTimerIfNeeded() {
        guard progress == .indeterminate, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, timer == nil else { return }
        let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.redraw() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func motionSettingsChanged() {
        guard screen == .live, !halted, progress == .indeterminate else { return }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            stopTimer()
            view?.animate(false)
        } else {
            view?.animate(true)
            startTimerIfNeeded()
        }
        NSApp.dockTile.display()
    }

    private func redraw() {
        guard !halted, let view else { return }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            stopTimer()
            view.animate(false)
            NSApp.dockTile.display()
            return
        }
        view.animate(true)
        NSApp.dockTile.display()
    }
}

private final class ProgressCapsuleView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 0.5, dy: 0.5)
        let radius = rect.height / 2
        let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
        NSColor.black.withAlphaComponent(0.65).setFill()
        path.fill()
        NSColor.white.withAlphaComponent(0.35).setStroke()
        path.lineWidth = 1
        path.stroke()
    }
}

@MainActor
final class DockTileView: NSView {
    private static let horizontalInset: CGFloat = 10
    private static let bottomInset: CGFloat = 10
    private static let capsuleHeight: CGFloat = 14
    private static let indicatorHorizontalPadding: CGFloat = 4

    private let imageView = NSImageView()
    private let capsule = ProgressCapsuleView()
    let indicator = NSProgressIndicator()
    private var animating = false

    init(icon: NSImage?) {
        super.init(frame: NSRect(x: 0, y: 0, width: 128, height: 128))
        autoresizingMask = [.width, .height]
        imageView.frame = bounds
        imageView.autoresizingMask = [.width, .height]
        imageView.image = icon
        imageView.imageScaling = .scaleProportionallyUpOrDown
        addSubview(imageView)
        addSubview(capsule)
        indicator.style = .bar
        indicator.minValue = 0
        addSubview(indicator)
        placeIndicator()
    }

    required init?(coder: NSCoder) { fatalError("DockTileView is built in code") }

    override func layout() {
        super.layout()
        placeIndicator()
    }

    func setIcon(_ icon: NSImage?) {
        if imageView.image !== icon { imageView.image = icon }
    }

    private func placeIndicator() {
        let width = max(0, bounds.width - Self.horizontalInset * 2)
        let capsuleRect = NSRect(x: Self.horizontalInset, y: Self.bottomInset, width: width, height: Self.capsuleHeight)
        capsule.frame = capsuleRect
        indicator.frame = NSRect(
            x: capsuleRect.minX + Self.indicatorHorizontalPadding,
            y: capsuleRect.minY,
            width: max(0, capsuleRect.width - Self.indicatorHorizontalPadding * 2),
            height: capsuleRect.height
        )
    }

    func update(_ progress: TaskProgress) {
        switch progress {
        case .idle:
            animate(false)
        case .indeterminate:
            indicator.isIndeterminate = true
            animate(!NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        case let .determinate(completed, total):
            animate(false)
            indicator.isIndeterminate = false
            indicator.maxValue = Double(total)
            indicator.doubleValue = Double(completed)
        }
    }

    func animate(_ active: Bool) {
        guard animating != active else { return }
        animating = active
        if active { indicator.startAnimation(nil) } else { indicator.stopAnimation(nil) }
    }
}
