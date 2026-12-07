import CoreText
import Foundation

/// Divide el subtítulo con las métricas y las reglas de corte del sistema para cada escritura.
enum SubtitlePagination {
    static func pages(for text: String, font: CTFont, width: CGFloat) -> [String] {
        guard width > 0 else { return [] }
        let attributes = [NSAttributedString.Key(kCTFontAttributeName as String): font]
        var lines: [String] = []
        for paragraph in text.split(whereSeparator: \.isNewline) {
            let source = String(paragraph).trimmingCharacters(in: .whitespaces) as NSString
            let attributed = NSAttributedString(string: source as String, attributes: attributes)
            let typesetter = CTTypesetterCreateWithAttributedString(attributed as CFAttributedString)
            var start = 0
            while start < source.length {
                let count = CTTypesetterSuggestLineBreak(typesetter, start, Double(width))
                var end = start + count
                if end < source.length {
                    // Core Text usa índices UTF-16. Conservá entero incluso un emoji compuesto.
                    let cluster = source.rangeOfComposedCharacterSequence(at: end)
                    end = cluster.location > start ? cluster.location : NSMaxRange(cluster)
                }
                let range = NSRange(location: start, length: end - start)
                let line = source.substring(with: range).trimmingCharacters(in: .whitespaces)
                if !line.isEmpty { lines.append(line) }
                start = end
            }
        }

        return stride(from: 0, to: lines.count, by: 2).map { first in
            lines[first..<min(first + 2, lines.count)].joined(separator: "\n")
        }
    }
}
