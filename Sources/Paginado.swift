import CoreText
import Foundation
import NaturalLanguage

/// Divide el subtítulo con las métricas y las reglas de corte del sistema para cada escritura.
enum SubtitlePagination {
    static func pages(for text: String, font: CTFont, width: CGFloat, maxLines: Int = 2) -> [String] {
        guard width > 0 else { return [] }
        let attributes = [NSAttributedString.Key(kCTFontAttributeName as String): font]
        var lines: [String] = []
        for sentence in sentences(in: text) {
            let source = sentence as NSString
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

        let limit = min(2, max(1, maxLines))
        return stride(from: 0, to: lines.count, by: limit).map { first in
            lines[first..<min(first + limit, lines.count)].joined(separator: "\n")
        }
    }

    static func singleSentence(in text: String) -> String? {
        let parts = sentences(in: text)
        return parts.count == 1 ? parts[0] : nil
    }

    private static let stops = ".…!?。！？．"
    private static let closingMarks = "»”’\"'」』）》】)]"
    private static let abbreviations: Set<String> = [
        "sr", "sra", "srta", "dr", "dra", "prof", "ud", "uds", "dña", "núm", "pág",
        "págs", "p", "ej", "av", "ee", "uu", "mr", "mrs", "ms"
    ]

    private static func sentences(in text: String) -> [String] {
        let tokenizer = NLTokenizer(unit: .sentence)
        var result: [String] = []
        for paragraph in text.split(whereSeparator: \.isNewline) {
            let line = String(paragraph).trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            tokenizer.string = line
            let range = line.startIndex..<line.endIndex
            let tokenEnds = Set(tokenizer.tokens(for: range).map(\.upperBound))
            var start = line.startIndex
            var cursor = start
            while cursor < line.endIndex {
                let mark = cursor
                let character = line[mark]
                cursor = line.index(after: cursor)
                guard stops.contains(character) else { continue }
                while cursor < line.endIndex, stops.contains(line[cursor]) {
                    cursor = line.index(after: cursor)
                }
                let marksEnd = cursor
                while cursor < line.endIndex, closingMarks.contains(line[cursor]) || stops.contains(line[cursor]) {
                    cursor = line.index(after: cursor)
                }
                let end = cursor
                while cursor < line.endIndex, line[cursor].isWhitespace {
                    cursor = line.index(after: cursor)
                }
                guard cursor < line.endIndex else { break }

                let marks = line[mark..<marksEnd]
                let next = line[cursor]
                // Mantener una cita con el verbo que le sigue («¿Quién?», preguntó).
                if ",;:，；：".contains(next) { continue }
                if marks == ".", isInternalPeriod(in: line, at: mark, next: cursor) { continue }

                // El tokenizador puede agrupar réplicas muy breves, sobre todo sin espacios.
                let strongEnd = marks.contains { "!?。！？".contains($0) }
                let nextOpening = "¿¡«“「『".contains(next)
                let systemEnd = tokenEnds.contains(marksEnd) || tokenEnds.contains(end) || tokenEnds.contains(cursor)
                // El reconocimiento puede devolver todas las frases en minúsculas.
                let periodBreak = marks == "." && (end < cursor || next.isUppercase)
                if systemEnd || strongEnd || nextOpening || periodBreak {
                    result.append(String(line[start..<end]))
                    start = cursor
                }
            }
            result.append(String(line[start...]))
        }
        return result
    }

    private static func isInternalPeriod(in text: String, at mark: String.Index, next: String.Index) -> Bool {
        let adjacent = text.index(after: mark) == next
        if adjacent, text[next].isNumber, mark > text.startIndex, text[text.index(before: mark)].isNumber {
            return true
        }
        let word = text[..<mark].reversed().prefix(while: \.isLetter).reversed()
        if word.count == 1 && word.first?.isUppercase == true { return true } // J. R. Pérez
        let lower = String(word).lowercased()
        if ["etc", "aprox", "tel", "vs"].contains(lower), text[next].isLowercase || text[next].isNumber {
            return true
        }
        return abbreviations.contains(lower)
    }
}
