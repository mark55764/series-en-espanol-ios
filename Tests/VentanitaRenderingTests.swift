import CoreImage
import CoreVideo
import XCTest
@testable import SeriesEnEspanol

final class VentanitaRenderingTests: XCTestCase {
    @MainActor
    func testLongSentenceFitsInTwoRowsIncludingOriginal() throws {
        let dialogue = "Regresa a casa cuando llegues al pueblo y pasa por el mercado para recoger los mapas."
        let source = "你到家以后给我打电话。"
        let line = SubtitlePresentation.Line(text: dialogue, original: source, isFinal: true)
        let safeArea = CGRect(origin: .zero, size: SubtitlePiP.renderSize).insetBy(dx: 24, dy: 12)
        for scale in [1.0, 1.4] {
            for bilingual in [true, false] {
                let layout = SubtitlePiP.layout(for: line, fontScale: scale, showOriginal: bilingual)
                XCTAssertEqual(layout.original, bilingual ? source : "")
                XCTAssertEqual(layout.pages.joined(separator: " ").split(whereSeparator: \.isWhitespace),
                               dialogue.split(whereSeparator: \.isWhitespace))
                let page = try XCTUnwrap(layout.pages.first)
                let lines = page.components(separatedBy: "\n")
                let frame = SubtitleFrame(spanish: page, original: layout.original, fontScale: scale)
                let buffer = try XCTUnwrap(SubtitlePiP.makePixelBuffer(frame))
                let result = try ink(in: buffer)
                XCTAssertEqual(result.spanish.count, bilingual ? 1 : 2)
                for (actual, text) in zip(result.spanish, lines) {
                    // Comparar con toda la tinta de esa línea dibujada sola por el mismo SDK.
                    let reference = SubtitleFrame(spanish: text, fontScale: scale)
                    let pixels = try XCTUnwrap(SubtitlePiP.makePixelBuffer(reference))
                    let entireLine = try XCTUnwrap(ink(in: pixels).spanish.first)
                    XCTAssertTrue(safeArea.contains(actual))
                    XCTAssertEqual(actual.width, entireLine.width, accuracy: 2)
                    XCTAssertEqual(actual.height, entireLine.height, accuracy: 2)
                }
                if bilingual {
                    XCTAssertTrue(safeArea.contains(result.original))
                    XCTAssertFalse(result.original.isNull)
                    let firstLine = try XCTUnwrap(result.spanish.first)
                    XCTAssertLessThan(result.original.maxY, firstLine.minY)
                } else {
                    XCTAssertTrue(result.original.isNull)
                }
                let mode = bilingual ? "bilingue" : "espanol"
                try attach(buffer, name: "subtitulos-\(Int((100 * scale).rounded()))-\(mode)")
            }
        }
    }

    @MainActor
    func testShortDialogueShowsTwoTurnsPerPageEvenWithOriginalEnabled() throws {
        let line = SubtitlePresentation.Line(text: "¿Venís? Sí. ¿Ahora? Enseguida.",
                                             original: "你来吗？对。现在吗？马上。", isFinal: true)
        for bilingual in [false, true] {
            let paginate: SubtitlePresentation.Paginator = {
                SubtitlePiP.layout(for: $0, fontScale: 1, showOriginal: bilingual)
            }
            var presentation = SubtitlePresentation()
            presentation.receive(line, at: .now, hold: 4, paginate: paginate)
            for (index, page) in ["¿Venís?\nSí.", "¿Ahora?\nEnseguida."].enumerated() {
                XCTAssertEqual(presentation.text, page)
                XCTAssertTrue(presentation.original.isEmpty)
                let frame = SubtitleFrame(spanish: presentation.text, original: presentation.original)
                let buffer = try XCTUnwrap(SubtitlePiP.makePixelBuffer(frame))
                let result = try ink(in: buffer)
                XCTAssertEqual(result.spanish.count, 2)
                XCTAssertTrue(result.original.isNull)
                if !bilingual { try attach(buffer, name: "dialogo-pagina-\(index + 1)") }
                let deadline = try XCTUnwrap(presentation.nextChange)
                presentation.advance(at: deadline, hold: 4, paginate: paginate)
            }
        }

        let abbreviated = SubtitlePresentation.Line(text: "¿La Dra. Li? Sí. No. Ya.",
                                                   original: "", isFinal: true)
        XCTAssertEqual(SubtitlePiP.layout(for: abbreviated, fontScale: 1, showOriginal: false).pages,
                       ["¿La Dra. Li?\nSí.", "No.\nYa."])

        let uneven = SubtitlePresentation.Line(text: "Ya voy.", original: "你来吗？好。", isFinal: true)
        XCTAssertTrue(SubtitlePiP.layout(for: uneven, fontScale: 1, showOriginal: true).original.isEmpty)
    }

    private func attach(_ buffer: CVPixelBuffer, name: String) throws {
        let context = CIContext(options: [.useSoftwareRenderer: true])
        let colorSpace = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let png = try XCTUnwrap(context.pngRepresentation(of: CIImage(cvPixelBuffer: buffer),
                                                          format: .RGBA8, colorSpace: colorSpace))
        let sample = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
        sample.name = name
        sample.lifetime = .keepAlways
        add(sample)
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
        var previousRow = -100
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
                if y - previousRow <= 8 {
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
