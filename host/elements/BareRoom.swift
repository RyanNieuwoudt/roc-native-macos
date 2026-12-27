import AppKit

/// Fields without a bezel stand in a box of the app's, one below the other, so their text starts at one
/// place and they are equally high. AppKit keeps more room around the text of some of them than around that of
/// a text field. The host has that room lie outside the edge by which it places a control, as AppKit does with a shadow.
/// A field with a background keeps the room, because the background fills it.
struct BareRoom {
    let top, leading, bottom: CGFloat
    /// How much higher the text stands by the line that AppKit names. For the smaller tokens it names
    /// one that is not under the text.
    let line: CGFloat

    static let none = BareRoom(top: 0, leading: 0, bottom: 0, line: 0)

    @MainActor private static var comboRooms: [Int: BareRoom] = [:]
    @MainActor private static var tokenRooms: [Int: BareRoom] = [:]

    @MainActor
    static func comboBox(_ size: NSControl.ControlSize) -> BareRoom {
        let key = Int(size.rawValue)
        if let cached = comboRooms[key] { return cached }
        let combo = NSComboBox()
        combo.isButtonBordered = false
        combo.stringValue = "HHHH"
        let room = measure(combo, size)
        comboRooms[key] = room
        return room
    }

    @MainActor
    static func tokenField(_ size: NSControl.ControlSize) -> BareRoom {
        let key = Int(size.rawValue)
        if let cached = tokenRooms[key] { return cached }
        let tokens = NSTokenField()
        tokens.tokenStyle = .plainSquared
        tokens.objectValue = ["HHHH"]
        let room = measure(tokens, size)
        tokenRooms[key] = room
        return room
    }

    /// A flipped host view so `alignmentRect(forFrame:)` uses top-down coordinates like `Stack`.
    private final class FlippedMeasureView: NSView {
        override var isFlipped: Bool { true }
    }

    @MainActor
    private static func measure(_ other: NSTextField, _ size: NSControl.ControlSize) -> BareRoom {
        let container = FlippedMeasureView(frame: NSRect(x: 0, y: 0, width: 200, height: 60))
        let text = NSTextField(string: "HHHH")
        for view in [text, other] {
            view.controlSize = size
            view.font = .systemFont(ofSize: NSFont.systemFontSize(for: size))
            view.isBezeled = false
            view.isBordered = false
            view.drawsBackground = false
            view.textColor = .black
            container.addSubview(view)
            view.frame = NSRect(x: 0, y: 0, width: 200, height: view.intrinsicContentSize.height)
        }
        guard let textInk = inkBounds(of: text), let otherInk = inkBounds(of: other) else { return .none }
        let textAR = text.alignmentRect(forFrame: text.bounds)
        let otherAR = other.alignmentRect(forFrame: other.bounds)
        let extraHeight = other.intrinsicContentSize.height - text.intrinsicContentSize.height
        let top = (otherInk.maxY - textInk.maxY).rounded(.up)
        let leading = (otherInk.minX - otherAR.minX) - (textInk.minX - textAR.minX)
        let bottom = extraHeight - top
        let line = other.firstBaselineOffsetFromTop - text.firstBaselineOffsetFromTop
        return BareRoom(top: top, leading: leading, bottom: bottom, line: line)
    }

    @MainActor
    private static func inkBounds(of view: NSTextField) -> NSRect? {
        let part = NSRect(x: 0, y: 0, width: min(60, view.bounds.width), height: view.bounds.height)
        let scale: CGFloat = 2
        let wide = Int((part.width * scale).rounded(.up))
        let high = Int((part.height * scale).rounded(.up))
        guard wide > 0, high > 0, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: wide * 4,
                                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = ctx.data
        else { return nil }
        ctx.scaleBy(x: scale, y: scale)
        ctx.translateBy(x: 0, y: CGFloat(high) / scale)
        ctx.scaleBy(x: 1, y: -1)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
        view.displayIgnoringOpacity(part, in: NSGraphicsContext.current!)
        NSGraphicsContext.restoreGraphicsState()
        let pixels = UnsafeBufferPointer(start: data.assumingMemoryBound(to: UInt8.self), count: wide * high * 4)
        var (left, right, top, bottom) = (wide, -1, high, -1)
        for y in 0..<high {
            let row = y * wide * 4
            for x in 0..<wide where pixels[row + x * 4 + 3] > 76 {
                left = min(left, x)
                right = max(right, x)
                top = min(top, y)
                bottom = max(bottom, y)
            }
        }
        guard right >= left, bottom >= top else { return nil }
        return NSRect(x: CGFloat(left) / scale, y: CGFloat(top) / scale,
                      width: CGFloat(right + 1 - left) / scale, height: CGFloat(bottom + 1 - top) / scale)
    }

    func beside(_ usual: NSEdgeInsets, _ direction: NSUserInterfaceLayoutDirection) -> NSEdgeInsets {
        let mirrored = direction == .rightToLeft
        return NSEdgeInsets(top: usual.top + top, left: usual.left + (mirrored ? 0 : leading), bottom: usual.bottom + bottom, right: usual.right + (mirrored ? leading : 0))
    }
}
