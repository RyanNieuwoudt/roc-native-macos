import AppKit
import Metal
@testable import HostCore
@testable import HostDrawing
@testable import HostTestSupport
@testable import RocHost

/// Surface stroke styles, even-odd fills, clips, and fixed-size symbols.
@MainActor
enum SurfaceMarkTests {
    static let cases: [Case] = [
        Case("SurfaceMarkTests.parseRejectsInvalidDashPatterns") { try parseRejectsInvalidDashPatterns() },
        Case("SurfaceMarkTests.parseEnforcesClipSaveAndAxisAlignedRules") { try parseEnforcesClipSaveAndAxisAlignedRules() },
        Case("SurfaceMarkTests.parseHandlesPlainPenDefaultsAndSymbols") { try parseHandlesPlainPenDefaultsAndSymbols() },
        Case("SurfaceMarkTests.dashSplitterBoundsLongLinesAndCaches") { try dashSplitterBoundsLongLinesAndCaches() },
        Case("SurfaceMarkTests.cgDrawsDashesEvenOddClipsJoinsAndSymbols") { try cgDrawsDashesEvenOddClipsJoinsAndSymbols() },
        Case("SurfaceMarkTests.metalMatchesCgForEvenOddClipJoinsAndDashes") { try metalMatchesCgForEvenOddClipJoinsAndDashes() },
        Case("SurfaceMarkTests.singularMatrixUnderConstantPenIsSafe") { try singularMatrixUnderConstantPenIsSafe() },
    ]

    private static func expectParseFailure(_ scene: String, containing snippet: String? = nil) throws {
        switch Scene.parseResult(scene) {
        case .success:
            throw CheckFailure(message: "Expected Scene.parseResult to reject:\n\(scene)", file: #fileID, line: #line)
        case let .failure(error):
            if let snippet, !error.message.contains(snippet) {
                throw CheckFailure(message: "Expected error containing '\(snippet)', got: \(error.message)", file: #fileID, line: #line)
            }
        }
    }

    private static func expectParseSuccess(_ scene: String) throws -> [SceneMark] {
        switch Scene.parseResult(scene) {
        case let .success(marks): return marks
        case let .failure(error):
            throw CheckFailure(message: "Expected Scene.parseResult to accept scene, got: \(error.message)", file: #fileID, line: #line)
        }
    }

    private static func renderCG(_ scene: String, width: Int = 120, height: Int = 120) throws -> NSBitmapImageRep {
        let marks = try expectParseSuccess(scene)
        let steps = DrawingSurface.resolve(marks, at: 0)
        let scale = 2.0
        let px = Int(Double(width) * scale), py = Int(Double(height) * scale)
        guard let c = DrawingSurface.makeBitmapContext(width: px, height: py, scale: scale) else {
            throw CheckFailure(message: "Could not create CG bitmap context.", file: #fileID, line: #line)
        }
        c.setFillColor(NSColor.black.cgColor)
        c.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let viewClip = ClipRect(minX: 0, minY: 0, maxX: Double(width), maxY: Double(height))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
        DrawingSurface.render(steps, in: c, mapping: Mapping(scale: 1, dx: 0, dy: 0), viewClip: viewClip)
        NSGraphicsContext.restoreGraphicsState()
        let image = try require(c.makeImage(), "CG bitmap made no image.")
        return NSBitmapImageRep(cgImage: image)
    }

    private static func cgPixel(_ bitmap: NSBitmapImageRep, _ x: Double, _ y: Double) -> [Int] {
        let px = min(max(0, Int(x * 2)), bitmap.pixelsWide - 1)
        let py = min(max(0, Int(y * 2)), bitmap.pixelsHigh - 1)
        guard let c = bitmap.colorAt(x: px, y: py)?.usingColorSpace(.sRGB) else { return [0, 0, 0, 0] }
        return [
            Int((c.redComponent * 100).rounded()),
            Int((c.greenComponent * 100).rounded()),
            Int((c.blueComponent * 100).rounded()),
            Int((c.alphaComponent * 100).rounded()),
        ]
    }

    private static func renderMetal(_ renderer: MetalRenderer, _ scene: String, width: Int = 120, height: Int = 120) throws -> MetalTarget {
        let marks = try expectParseSuccess(scene)
        let steps = DrawingSurface.resolve(marks, at: 0)
        let scale = 2.0
        let target = MetalTarget(renderer: renderer, width: Int(Double(width) * scale), height: Int(Double(height) * scale), scale: scale)
        let viewClip = ClipRect(minX: 0, minY: 0, maxX: Double(width), maxY: Double(height))
        let tess = Tessellation(steps, base: Affine(), viewClip: viewClip)
        let commands = try require(target.render(tess, background: [0, 0, 0, 1], trail: nil, fade: 1), "Metal target returned no command buffer.")
        commands.commit()
        commands.waitUntilCompleted()
        return target
    }

    private static func metalPixel(_ target: MetalTarget, _ x: Double, _ y: Double) -> [Int] {
        let p = target.pixel(Int(x * target.scale), Int(y * target.scale))
        return DrawingSurface.percentages(p[0], p[1], p[2], p[3])
    }

    /// Horizontal ink span (minX...maxX in points) where red > 50%.
    private static func redWidth(_ bitmap: NSBitmapImageRep, y: Double, width: Int) -> Int {
        var xs: [Int] = []
        let py = min(max(0, Int(y * 2)), bitmap.pixelsHigh - 1)
        for px in 0..<(width * 2) {
            if let c = bitmap.colorAt(x: px, y: py)?.usingColorSpace(.sRGB), c.redComponent > 0.5 {
                xs.append(px)
            }
        }
        guard let first = xs.first, let last = xs.last else { return 0 }
        return last - first + 1
    }

    private static func redSpanOnMetal(_ target: MetalTarget, y: Double, width: Int) -> Int {
        var xs: [Int] = []
        let py = min(max(0, Int(y * target.scale)), target.height - 1)
        for px in 0..<target.width {
            let p = target.pixel(px, py)
            if p[0] > 128 { xs.append(px) }
        }
        guard let first = xs.first, let last = xs.last else { return 0 }
        return last - first + 1
    }

    private static func redThicknessVertical(_ bitmap: NSBitmapImageRep, x: Double, height: Int) -> Int {
        var count = 0
        let px = min(max(0, Int(x * 2)), bitmap.pixelsWide - 1)
        for py in 0..<(height * 2) {
            if let c = bitmap.colorAt(x: px, y: py)?.usingColorSpace(.sRGB), c.redComponent > 0.5 {
                count += 1
            }
        }
        return count
    }

    // MARK: - Parse bounds

    private static func parseRejectsInvalidDashPatterns() throws {
        // 0 lengths, 17 lengths, trailing comma, negative, NaN/Inf, zero sum, NaN/Inf phase
        try expectParseFailure("stroke red 2 dash=0: line 2 0 0 10 0", containing: "1 to 16")
        let seventeen = Array(repeating: "1", count: 17).joined(separator: ",")
        try expectParseFailure("stroke red 2 dash=0:\(seventeen) line 2 0 0 10 0", containing: "1 to 16")
        try expectParseFailure("stroke red 2 dash=0:5, line 2 0 0 10 0", containing: "non-negative")
        try expectParseFailure("stroke red 2 dash=0:5,-1 line 2 0 0 10 0", containing: "non-negative")
        try expectParseFailure("stroke red 2 dash=0:nan,1 line 2 0 0 10 0", containing: "non-negative")
        try expectParseFailure("stroke red 2 dash=0:inf,1 line 2 0 0 10 0", containing: "non-negative")
        try expectParseFailure("stroke red 2 dash=0:0,0 line 2 0 0 10 0", containing: "positive finite sum")
        try expectParseFailure("stroke red 2 dash=nan:5,3 line 2 0 0 10 0", containing: "finite phase")
        try expectParseFailure("stroke red 2 dash=inf:5,3 line 2 0 0 10 0", containing: "finite phase")
        try expectParseFailure("stroke red 2 join=sharp line 2 0 0 10 0", containing: "join=")
        try expectParseFailure("stroke red 2 cap=flat line 2 0 0 10 0", containing: "cap=")
        try expectParseFailure("stroke red 2 join=miter join=bevel line 2 0 0 10 0", containing: "duplicate join")
        // Valid 1-length, 16-length, negative finite phase
        _ = try expectParseSuccess("stroke red 2 dash=-2.5:4 line 2 0 0 10 0")
        let sixteen = Array(repeating: "1", count: 16).joined(separator: ",")
        _ = try expectParseSuccess("stroke red 2 dash=0:\(sixteen) line 2 0 0 10 0")
    }

    private static func parseEnforcesClipSaveAndAxisAlignedRules() throws {
        // Negative and non-finite clip dimensions
        try expectParseFailure("clip 0 0 -1 10", containing: "not negative")
        try expectParseFailure("clip 0 0 10 -1", containing: "not negative")
        try expectParseFailure("clip 0 0 2000000 10", containing: "finite number")
        try expectParseFailure("clip nan 0 10 10", containing: "finite number")
        // Zero-area clip is valid
        _ = try expectParseSuccess("save\nclip 10 10 0 20\nrestore")
        _ = try expectParseSuccess("save\nclip 10 10 20 0\nrestore")
        // Unmatched restore
        try expectParseFailure("restore", containing: "no save")
        // Save depth 64 allowed, 65 rejected
        let depth64 = (Array(repeating: "save", count: 64) + Array(repeating: "restore", count: 64)).joined(separator: "\n")
        _ = try expectParseSuccess(depth64)
        let depth65 = (Array(repeating: "save", count: 65) + Array(repeating: "restore", count: 65)).joined(separator: "\n")
        try expectParseFailure(depth65, containing: "exceeds 64")
        // Unclosed save with active clip
        try expectParseFailure("save\nclip 0 0 10 10", containing: "unclosed save")
        // Rotate / skew before clip rejected; Save -> Rotate -> Restore -> Clip allowed
        try expectParseFailure("rotate 0.5\nclip 0 0 10 10", containing: "line 2")
        try expectParseFailure("save\nrotate 0.5\nclip 0 0 10 10\nrestore", containing: "line 3")
        try expectParseFailure("save\nrotate 0.5\nsave\nclip 0 0 10 10\nrestore\nrestore", containing: "line 4")
        try expectParseFailure("matrix 1 0.1 0 1 0 0\nclip 0 0 10 10", containing: "line 2")
        try expectParseFailure("matrix 1 0 0.1 1 0 0\nclip 0 0 10 10", containing: "line 2")
        _ = try expectParseSuccess("save\nrotate 0.5\nrestore\nclip 0 0 10 10")
        _ = try expectParseSuccess("save\nmatrix 2 0 0 3 10 20\nclip 0 0 10 10\nrestore")
    }

    private static func parseHandlesPlainPenDefaultsAndSymbols() throws {
        let marks = try expectParseSuccess("stroke blue 1.5 line 2 0 0 10 0")
        guard case let .stroke(_, _, "blue", _, pen, cache) = marks[0] else {
            throw CheckFailure(message: "Expected stroke mark.", file: #fileID, line: #line)
        }
        try check(pen == PenStyle.standard && cache != nil, "Plain pen did not preserve defaults or create cache.")

        for kind in SymbolShape.allCases {
            _ = try expectParseSuccess("symbol \(kind.rawValue) 10 20 8 red none")
            _ = try expectParseSuccess("symbol \(kind.rawValue) 10 20 8 none scaling=with-scene stroke blue 1.5 join=miter cap=butt dash=0:4,2")
        }
        try expectParseFailure("symbol circle 10 20 -1 red none", containing: "not negative")
        try expectParseFailure("symbol hexagon 10 20 8 red none", containing: "not a symbol kind")
        _ = try expectParseSuccess("fill-evenodd green path 4 M 0 0 L 10 0 L 10 10 Z")
    }

    // MARK: - DashSplitter bounds & caching

    private static func dashSplitterBoundsLongLinesAndCaches() throws {
        let view = ClipRect(minX: 0, minY: 0, maxX: 200, maxY: 100)
        let longLine = [(points: [-500_000.0, 50.0, 500_000.0, 50.0], closed: false)]

        // 0.1 on / 0.1 off -> period 0.2 < 0.5 px -> solid at painted share 0.5, runCount == 1
        let tiny = StrokeDash(lengths: [0.1, 0.1], phase: 0)
        let tinyResult = DashSplitter.split(subpaths: longLine, dash: tiny, cap: .butt, clip: view, unitScale: 1.0)
        guard case let .solid(alphaScale) = tinyResult, abs(alphaScale - 0.5) < 1e-9 else {
            throw CheckFailure(message: "Expected solid(0.5) for 0.1 dashes, got \(tinyResult).", file: #fileID, line: #line)
        }
        try check(tinyResult.runCount == 1, "Tiny dash produced \(tinyResult.runCount) runs.")

        // 1.0 on / 1.0 off across 1,000,000 units clipped to 200px view -> <= 2 * 200 runs
        let onePx = StrokeDash(lengths: [1.0, 1.0], phase: 0)
        let clippedResult = DashSplitter.split(subpaths: longLine, dash: onePx, cap: .butt, clip: view, unitScale: 1.0)
        try check(clippedResult.runCount > 50 && clippedResult.runCount <= 2 * 200, "Clipped 1px dash made \(clippedResult.runCount) runs.")

        // 16-element dense pattern with period 0.64 (8 on runs -> 0.08 spacing < 0.5) falls back to solid
        let dense = StrokeDash(lengths: Array(repeating: 0.04, count: 16), phase: 0)
        let denseResult = DashSplitter.split(subpaths: longLine, dash: dense, cap: .butt, clip: view, unitScale: 1.0)
        guard case let .solid(denseShare) = denseResult, abs(denseShare - 0.5) < 1e-9 else {
            throw CheckFailure(message: "Expected solid(0.5) for dense 16-element dash, got \(denseResult).", file: #fileID, line: #line)
        }

        // Odd-length pattern doubles cleanly
        let odd = StrokeDash(lengths: [10], phase: 0)
        let oddResult = DashSplitter.split(subpaths: [(points: [0, 10, 40, 10], closed: false)], dash: odd, cap: .butt, clip: view, unitScale: 1.0)
        try check(oddResult.runCount == 2, "Expected 2 runs for [10] over 40px, got \(oddResult.runCount).")

        // StrokeCache reuses result when key is unchanged
        let cache = StrokeCache(path: [.move(0, 10), .line(40, 10)])
        let pen = PenStyle(join: .round, cap: .butt, dash: odd, scaling: .withScene)
        let key = StrokeCache.DashKey(scale: 1.0, clip: view, pen: pen)
        let first = cache.dashRuns(key: key, tolerance: 0.25)
        let second = cache.dashRuns(key: key, tolerance: 0.25)
        try check(first.runCount == second.runCount && first.runCount == 2, "Cache changed run count unexpectedly.")
    }

    // MARK: - Core Graphics rendering

    private static func cgDrawsDashesEvenOddClipsJoinsAndSymbols() throws {
        // Dashed horizontal line: run pixel is red, gap pixel is black
        let dashed = try renderCG("stroke adaptive:ff0000:ff0000 6 cap=butt dash=0:20,20 line 2 10 40 110 40")
        try check(cgPixel(dashed, 20, 40)[0] > 80, "Dash run pixel was not painted: \(cgPixel(dashed, 20, 40)).")
        try check(cgPixel(dashed, 40, 40)[0] < 10, "Dash gap pixel was painted: \(cgPixel(dashed, 40, 40)).")

        // Even-odd hole vs nonzero filled hole (both CW subpaths so nonzero fills the hole)
        let holePath = "path 10 M 10 10 L 110 10 L 110 110 L 10 110 Z M 35 35 L 85 35 L 85 85 L 35 85 Z"
        let evenOdd = try renderCG("fill-evenodd adaptive:ff0000:ff0000 \(holePath)")
        let nonzero = try renderCG("fill adaptive:ff0000:ff0000 \(holePath)")
        try check(cgPixel(evenOdd, 20, 20)[0] > 80 && cgPixel(evenOdd, 60, 60)[0] < 10, "Even-odd fill did not cut out hole.")
        try check(cgPixel(nonzero, 20, 20)[0] > 80 && cgPixel(nonzero, 60, 60)[0] > 80, "Nonzero fill did not fill inner CW square.")

        // Clip stops line outside area; zero-area clip draws nothing until restore
        let clipped = try renderCG("save\nclip 10 10 40 40\nstroke adaptive:ff0000:ff0000 6 line 2 0 30 100 30\nrestore")
        try check(cgPixel(clipped, 30, 30)[0] > 80 && cgPixel(clipped, 70, 30)[0] < 10, "Clip did not stop line outside rect.")
        let emptyClip = try renderCG("save\nclip 10 10 0 40\nfill adaptive:ff0000:ff0000 rect 0 0 120 120\nrestore\nfill adaptive:00ff00:00ff00 rect 80 80 20 20")
        try check(cgPixel(emptyClip, 30, 30)[0] < 10 && cgPixel(emptyClip, 90, 90)[1] > 80, "Zero-area clip leaked or broke restore.")

        // Save -> Rotate -> Restore -> Clip succeeds
        let rotRestoreClip = try renderCG("save\nrotate 0.5\nrestore\nsave\nclip 10 10 50 50\nfill adaptive:ff0000:ff0000 rect 0 0 100 100\nrestore")
        try check(cgPixel(rotRestoreClip, 30, 30)[0] > 80 && cgPixel(rotRestoreClip, 80, 80)[0] < 10, "Save->Rotate->Restore->Clip failed.")

        // Miter join at 90° fills outer corner pixel; round join leaves it
        let corner = "line 3 20 60 60 60 60 100"
        let miter = try renderCG("stroke adaptive:ff0000:ff0000 20 join=miter \(corner)")
        let round = try renderCG("stroke adaptive:ff0000:ff0000 20 join=round \(corner)")
        // Outer corner is at (70, 50); true corner pixel (69, 51) is outside radius-10 disk centered at (60, 60)
        try check(cgPixel(miter, 69, 51)[0] > 80, "Miter join missed outer corner pixel.")
        try check(cgPixel(round, 69, 51)[0] < 10, "Round join filled outer corner pixel.")

        // Acute miter past limit 10.0 falls back to bevel (vertex at (60, 60), tip would reach ~x=175)
        let acute = "line 3 10 56 60 60 10 64"
        let acuteMiter = try renderCG("stroke adaptive:ff0000:ff0000 10 join=miter \(acute)")
        let acuteBevel = try renderCG("stroke adaptive:ff0000:ff0000 10 join=bevel \(acute)")
        try check(cgPixel(acuteMiter, 75, 60)[0] < 10 && cgPixel(acuteBevel, 75, 60)[0] < 10, "Acute miter spiked past limit 10.0.")

        // Constant-width pen under Scale(4, 4) matches unscaled thickness
        let unscaledPen = try renderCG("stroke adaptive:ff0000:ff0000 6 scaling=constant line 2 10 60 110 60")
        let scaledPen = try renderCG("scale 4 4\nstroke adaptive:ff0000:ff0000 6 scaling=constant line 2 2 15 28 15")
        let t1 = redThicknessVertical(unscaledPen, x: 50, height: 120)
        let t2 = redThicknessVertical(scaledPen, x: 50, height: 120)
        try check(abs(t1 - t2) <= 1, "Constant pen thickness changed under Scale(4, 4): \(t1) vs \(t2).")

        // Symbol of each kind: Constant under Scale(4, 4) matches Scale(1, 1); WithScene is 4x wider
        for kind in SymbolShape.allCases {
            let s1 = try renderCG("symbol \(kind.rawValue) 60 60 12 adaptive:ff0000:ff0000 none")
            let s4 = try renderCG("scale 4 4\nsymbol \(kind.rawValue) 15 15 12 adaptive:ff0000:ff0000 none")
            let w1 = redWidth(s1, y: 60, width: 120)
            let w4 = redWidth(s4, y: 60, width: 120)
            try check(w1 > 0 && abs(w1 - w4) <= 2, "Constant symbol \(kind.rawValue) width changed under Scale(4,4): \(w1) vs \(w4).")
        }
        let ws1 = try renderCG("symbol square 60 60 10 adaptive:ff0000:ff0000 scaling=with-scene none")
        let ws4 = try renderCG("scale 4 4\nsymbol square 15 15 10 adaptive:ff0000:ff0000 scaling=with-scene none")
        let sw1 = redWidth(ws1, y: 60, width: 120)
        let sw4 = redWidth(ws4, y: 60, width: 120)
        try check(abs(sw4 - sw1 * 4) <= 2, "WithScene square symbol did not scale 4x: \(sw1) vs \(sw4).")
    }

    // MARK: - Metal parity

    private static func metalMatchesCgForEvenOddClipJoinsAndDashes() throws {
        guard let renderer = try SurfaceMetalTests.readyRenderer() else { return }

        // Dashed horizontal line
        let dashScene = "stroke adaptive:ff0000:ff0000 6 cap=butt dash=0:20,20 line 2 10 40 110 40"
        let dashMetal = try renderMetal(renderer, dashScene)
        try check(metalPixel(dashMetal, 20, 40)[0] > 80 && metalPixel(dashMetal, 40, 40)[0] < 10, "Metal dash mismatch.")

        // Even-odd fill cuts hole; nonzero fills hole
        let holePath = "path 10 M 10 10 L 110 10 L 110 110 L 10 110 Z M 35 35 L 85 35 L 85 85 L 35 85 Z"
        let eoMetal = try renderMetal(renderer, "fill-evenodd adaptive:ff0000:ff0000 \(holePath)")
        let nzMetal = try renderMetal(renderer, "fill adaptive:ff0000:ff0000 \(holePath)")
        try check(metalPixel(eoMetal, 20, 20)[0] > 80 && metalPixel(eoMetal, 60, 60)[0] < 10, "Metal even-odd fill did not cut hole.")
        try check(metalPixel(nzMetal, 20, 20)[0] > 80 && metalPixel(nzMetal, 60, 60)[0] > 80, "Metal nonzero fill did not fill hole.")

        // Clip scissor clamping and zero-area clip
        let clipMetal = try renderMetal(renderer, "save\nclip 10 10 40 40\nstroke adaptive:ff0000:ff0000 6 line 2 0 30 100 30\nrestore")
        try check(metalPixel(clipMetal, 30, 30)[0] > 80 && metalPixel(clipMetal, 70, 30)[0] < 10, "Metal clip did not stop line outside rect.")
        let zeroClipMetal = try renderMetal(renderer, "save\nclip 10 10 0 40\nfill adaptive:ff0000:ff0000 rect 0 0 120 120\nrestore\nfill adaptive:00ff00:00ff00 rect 80 80 20 20")
        try check(metalPixel(zeroClipMetal, 30, 30)[0] < 10 && metalPixel(zeroClipMetal, 90, 90)[1] > 80, "Metal zero-area clip leaked or broke restore.")
        // Clip fully outside target texture bounds does not crash
        let outClipMetal = try renderMetal(renderer, "save\nclip 500 500 40 40\nfill adaptive:ff0000:ff0000 rect 500 500 40 40\nrestore")
        try check(metalPixel(outClipMetal, 10, 10)[0] < 10, "Metal outside-bounds clip painted inside target.")

        // Miter join right-angle corner pixel vs round join; acute miter falls back to bevel
        let corner = "line 3 20 60 60 60 60 100"
        let miterMetal = try renderMetal(renderer, "stroke adaptive:ff0000:ff0000 20 join=miter \(corner)")
        let roundMetal = try renderMetal(renderer, "stroke adaptive:ff0000:ff0000 20 join=round \(corner)")
        try check(metalPixel(miterMetal, 69, 51)[0] > 80, "Metal miter join missed outer corner pixel.")
        try check(metalPixel(roundMetal, 69, 51)[0] < 10, "Metal round join filled outer corner pixel.")
        let acute = "line 3 10 56 60 60 10 64"
        let acuteMetal = try renderMetal(renderer, "stroke adaptive:ff0000:ff0000 10 join=miter \(acute)")
        try check(metalPixel(acuteMetal, 75, 60)[0] < 10, "Metal acute miter spiked past limit 10.0.")

        // Constant vs WithScene symbol scaling on Metal
        let ms1 = try renderMetal(renderer, "symbol square 60 60 10 adaptive:ff0000:ff0000 none")
        let ms4 = try renderMetal(renderer, "scale 4 4\nsymbol square 15 15 10 adaptive:ff0000:ff0000 none")
        let mw1 = redSpanOnMetal(ms1, y: 60, width: 120)
        let mw4 = redSpanOnMetal(ms4, y: 60, width: 120)
        try check(mw1 > 0 && abs(mw1 - mw4) <= 2, "Metal constant symbol width changed: \(mw1) vs \(mw4).")
        let mws4 = try renderMetal(renderer, "scale 4 4\nsymbol square 15 15 10 adaptive:ff0000:ff0000 scaling=with-scene none")
        try check(abs(redSpanOnMetal(mws4, y: 60, width: 120) - mw1 * 4) <= 2, "Metal WithScene symbol did not scale 4x.")
    }

    private static func singularMatrixUnderConstantPenIsSafe() throws {
        let scene = "matrix 0 0 0 0 20 20\nstroke adaptive:ff0000:ff0000 4 scaling=constant line 2 0 0 10 10\nsymbol circle 0 0 10 adaptive:ff0000:ff0000 none"
        let cg = try renderCG(scene)
        try check(cgPixel(cg, 20, 20)[0] < 10, "Singular matrix drew with Constant pen on CG.")
        guard let renderer = try SurfaceMetalTests.readyRenderer() else { return }
        let metal = try renderMetal(renderer, scene)
        try check(metalPixel(metal, 20, 20)[0] < 10, "Singular matrix drew with Constant pen on Metal.")
    }
}
