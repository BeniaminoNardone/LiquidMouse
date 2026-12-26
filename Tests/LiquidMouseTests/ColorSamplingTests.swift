import AppKit
import Testing
@testable import LiquidMouse

/// Render the production layers to a transparent bitmap, without screen access or a running window server.
struct ColorSamplingTests {
    private let screen = CGSize(width: 128, height: 128)

    private func render(_ artwork: CursorArtwork, scale: CGFloat) throws -> CGContext {
        let surface = CALayer()
        surface.bounds = CGRect(origin: .zero, size: screen)
        surface.contentsScale = scale
        surface.addSublayer(artwork.layer)
        defer { artwork.layer.removeFromSuperlayer() }
        let size = Int(screen.width * scale)
        let bitmap = try #require(CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                                            bytesPerRow: size * 4, space: CGColorSpaceCreateDeviceRGB(),
                                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        bitmap.scaleBy(x: scale, y: scale)
        surface.render(in: bitmap)
        return bitmap
    }

    private func alpha(_ bitmap: CGContext, _ x: Int, _ y: Int) -> UInt8 {
        bitmap.data!.assumingMemoryBound(to: UInt8.self)[(bitmap.height - 1 - y) * bitmap.bytesPerRow + x * 4 + 3]
    }

    @Test func everyLiquidShapeLeavesTheSampleClearWithoutDisappearing() throws {
        let artwork = CursorArtwork()
        for form in CursorForm.allCases {
            for context in allContexts where context != .other && context != .hidden {
                var body = LiquidBody(at: .zero)
                body.tuning.form = form
                for _ in 0..<90 {
                    body.step(to: .zero, dt: 1 / 60, context: context, pressed: false, present: true)
                }
                for scale: CGFloat in [1, 2] {
                    artwork.setScale(scale)
                    artwork.drawBody(body.shape, at: CGPoint(x: 64, y: 64), reach: body.tuning.reach,
                                     look: .light, screenSize: screen)
                    let bitmap = try render(artwork, scale: scale)
                    let center = Int(64 * scale)
                    for x in center..<(center + Int(scale)) {
                        for y in (center - Int(scale))..<center { #expect(alpha(bitmap, x, y) == 0) }
                    }
                    let bytes = try #require(bitmap.data).assumingMemoryBound(to: UInt8.self)
                    let visible = stride(from: 3, to: bitmap.height * bitmap.bytesPerRow, by: 4)
                        .contains { bytes[$0] > 128 }
                    #expect(visible, "Missing \(form), \(context) at \(scale)×")
                }
            }
        }
    }

    @Test func samplesAtTheEdgesAndOverAMovingTrail() throws {
        let artwork = CursorArtwork()
        let trail = LiquidBody.Shape(strokes: [[.init(center: CGPoint(x: -30, y: -7), radius: 4),
                                                .init(center: .zero, radius: 6)]])
        for scale: CGFloat in [1, 2] {
            artwork.setScale(scale)
            for point in [CGPoint.zero, CGPoint(x: 128, y: 128), CGPoint(x: 0.1, y: 127.9),
                          CGPoint(x: 127.99, y: 0.02), CGPoint(x: 51.25, y: 67.75)] {
                artwork.drawBody(trail, at: point, reach: 80.25, look: .dark, screenSize: screen)
                let bitmap = try render(artwork, scale: scale)
                let x = min(Int(point.x * scale), bitmap.width - 1)
                let y = max(Int(ceil(point.y * scale)) - 1, 0)
                #expect(alpha(bitmap, x, y) == 0)
            }
        }
        #expect(artwork.clear())
        #expect(!artwork.clear())
        #expect(artwork.layer.isHidden)
    }

    @Test func maskingOnlyChangesThePointUnderTheTip() throws {
        let artwork = CursorArtwork()
        let shape = LiquidBody.Shape(strokes: [[.init(center: CGPoint(x: -15, y: 7), radius: 3),
                                                .init(center: .zero, radius: 6)]],
                                     splash: [[.init(center: CGPoint(x: 4, y: -3), radius: 2)]])
        for scale: CGFloat in [1, 2] {
            artwork.setScale(scale)
            artwork.drawBody(shape, at: CGPoint(x: 64, y: 64), reach: 21, look: .dark, screenSize: screen)
            let clear = try render(artwork, scale: scale)
            let mask = artwork.layer.mask
            artwork.layer.mask = nil
            let original = try render(artwork, scale: scale)
            artwork.layer.mask = mask
            let pixels = try #require(clear.data).assumingMemoryBound(to: UInt32.self)
            let reference = try #require(original.data).assumingMemoryBound(to: UInt32.self)
            var changed = 0
            for index in 0..<(clear.width * clear.height) where pixels[index] != reference[index] {
                changed += 1
            }
            #expect(changed == Int(scale * scale))
        }
    }

    @Test func stationaryCursorFillsBackInAfterRecording() throws {
        for scale: CGFloat in [1, 2] {
            for form in CursorForm.allCases {
                for radius in [4.0, 6.5] {
                    var body = LiquidBody(at: .zero)
                    body.tuning.form = form
                    body.tuning.dotRadius = radius
                    for _ in 0..<90 {
                        body.step(to: .zero, dt: 1 / 60, context: .pointer, pressed: false, present: true)
                    }
                    let artwork = CursorArtwork()
                    artwork.setScale(scale)
                    artwork.drawBody(body.shape, at: CGPoint(x: 64, y: 64), reach: body.tuning.reach,
                                     look: .dark, screenSize: screen)
                    let center = Int(64 * scale)
                    for recording in [false, true, false] {
                        artwork.protectsSample = recording
                        let bitmap = try render(artwork, scale: scale)
                        #expect((alpha(bitmap, center, center - 1) == 0) == recording)
                    }
                }
            }
        }
    }

    @Test func sameSnappedPositionCanSampleADifferentPoint() throws {
        let artwork = CursorArtwork()
        let shape = LiquidBody.Shape(strokes: [[.init(center: .zero, radius: 4)]])
        for scale: CGFloat in [1, 2] {
            artwork.setScale(scale)
            for offset: CGFloat in [-0.1, 0, 0.1] {
                let position = CGPoint(x: 60 + offset, y: 60 + offset)
                #expect(artwork.drawBody(shape, at: position, reach: 30, look: .dark, screenSize: screen))
                let bitmap = try render(artwork, scale: scale)
                // Independently convert to top-left device coordinates, as a picker would.
                let left = Int(floor(position.x) * scale)
                let top = Int(floor(screen.height - position.y) * scale)
                for dx in 0..<Int(scale) {
                    for dy in 0..<Int(scale) {
                        #expect(alpha(bitmap, left + dx, bitmap.height - 1 - top - dy) == 0)
                    }
                }
            }
        }
    }

    @Test func clickPointStaysClearThroughASplashAndScreenChanges() throws {
        let artwork = CursorArtwork()
        let shape = LiquidBody.Shape(strokes: [[.init(center: .zero, radius: 7)]],
                                     splash: [[.init(center: .zero, radius: 4)],
                                              [.init(center: CGPoint(x: 52, y: -7), radius: 3)]])
        for scale: CGFloat in [1, 2, 1] {
            artwork.setScale(scale)
            let point = CGPoint(x: 60.3, y: 62.7)
            #expect(artwork.drawBody(shape, at: point, reach: 21, look: .dark, screenSize: screen))
            #expect(!artwork.drawBody(shape, at: point, reach: 21, look: .dark, screenSize: screen))
            let bitmap = try render(artwork, scale: scale)
            let x = Int((point.x * scale).rounded()), y = Int((point.y * scale).rounded())
            let sx = Int(60 * scale), sy = Int(62 * scale)
            for dx in 0..<Int(scale) {
                for dy in 0..<Int(scale) { #expect(alpha(bitmap, sx + dx, sy + dy) == 0) }
            }
            #expect(alpha(bitmap, sx - 1, sy) > 0)
            #expect(alpha(bitmap, sx + Int(scale), sy) > 0)
            #expect(alpha(bitmap, x + Int(52 * scale), y - Int(7 * scale)) > 0)
        }
    }
}
