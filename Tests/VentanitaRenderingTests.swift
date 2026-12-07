import CoreImage
import CoreVideo
import XCTest
@testable import SeriesEnEspanol

final class VentanitaRenderingTests: XCTestCase {
    @MainActor
    func testTwoSpanishLinesFitWithAndWithoutOriginal() async throws {
        let dialogue = "Regresa a casa cuando llegues al pueblo y pasa por el mercado para recoger los mapas."
        let imageContext = CIContext(options: [.useSoftwareRenderer: true])
        let colorSpace = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        for scale in [1.0, 1.4] {
            let pages = SubtitlePiP.pages(for: dialogue, fontScale: scale)
            let page = try XCTUnwrap(pages.first)
            let lines = page.components(separatedBy: "\n")
            XCTAssertEqual(lines.count, 2)

            var frame = SubtitleFrame(spanish: page, original: "你到家以后给我打电话。", fontScale: scale)
            // Cada línea, dibujada sola, da la referencia de tinta completa en este mismo SDK.
            let reference = try lines.map { line in
                var single = frame
                single.spanish = line
                let pixels = try XCTUnwrap(SubtitlePiP.makePixelBuffer(single))
                return try XCTUnwrap(ink(in: pixels).spanish.first)
            }
            for showOriginal in [true, false] {
                frame.showOriginal = showOriginal
                let buffer = try XCTUnwrap(SubtitlePiP.makePixelBuffer(frame))
                let image = CIImage(cvPixelBuffer: buffer)
                let png = try XCTUnwrap(imageContext.pngRepresentation(of: image, format: .RGBA8, colorSpace: colorSpace))
                let sample = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
                let mode = showOriginal ? "bilingue" : "espanol"
                sample.name = "subtitulos-\(Int((100 * scale).rounded()))-\(mode)"
                sample.lifetime = .keepAlways
                add(sample)
                let result = try ink(in: buffer)
                let safeArea = CGRect(origin: .zero, size: SubtitlePiP.renderSize).insetBy(dx: 24, dy: 12)
                XCTAssertEqual(result.spanish.count, 2, "Escala \(scale), original \(showOriginal)")
                for (actual, entireLine) in zip(result.spanish, reference) {
                    XCTAssertTrue(safeArea.contains(actual))
                    XCTAssertEqual(actual.width, entireLine.width, accuracy: 2)
                    XCTAssertEqual(actual.height, entireLine.height, accuracy: 2)
                }
                if showOriginal {
                    XCTAssertTrue(safeArea.contains(result.original))
                    let firstLine = try XCTUnwrap(result.spanish.first)
                    XCTAssertFalse(result.original.isNull)
                    XCTAssertLessThan(result.original.maxY, firstLine.minY)
                } else {
                    XCTAssertTrue(result.original.isNull)
                }
            }
        }
    }

    /// Lee las filas BGRA del fotograma, separando las líneas blancas de la tinta coral.
    private func ink(in buffer: CVPixelBuffer) throws -> (spanish: [CGRect], original: CGRect) {
        XCTAssertEqual(CVPixelBufferGetPixelFormatType(buffer), kCVPixelFormatType_32BGRA)
        let status = CVPixelBufferLockBaseAddress(buffer, .readOnly)
        guard status == kCVReturnSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        let bytes = try XCTUnwrap(CVPixelBufferGetBaseAddress(buffer)).assumingMemoryBound(to: UInt8.self)
        let width = CVPixelBufferGetWidth(buffer)
        let stride = CVPixelBufferGetBytesPerRow(buffer)
        var lines: [CGRect] = []
        var original = CGRect.null
        var previousRow = -2
        for y in 0..<CVPixelBufferGetHeight(buffer) {
            let row = bytes.advanced(by: y * stride)
            var spanishLeft = width, spanishRight = -1
            var originalLeft = width, originalRight = -1
            for x in 0..<width {
                let offset = 4 * x
                let blue = row[offset], green = row[offset + 1], red = row[offset + 2]
                if min(red, green, blue) > 210 {
                    spanishLeft = min(spanishLeft, x)
                    spanishRight = x
                } else if red > 160 && Int(red) - Int(green) > 35 && green > blue {
                    originalLeft = min(originalLeft, x)
                    originalRight = x
                }
            }
            if originalRight >= originalLeft {
                original = original.union(CGRect(x: originalLeft, y: y, width: originalRight - originalLeft + 1, height: 1))
            }
            if spanishRight >= spanishLeft {
                let band = CGRect(x: spanishLeft, y: y, width: spanishRight - spanishLeft + 1, height: 1)
                if y == previousRow + 1 {
                    lines[lines.count - 1] = lines[lines.count - 1].union(band)
                } else {
                    lines.append(band)
                }
                previousRow = y
            }
        }
        return (lines, original)
    }
}
