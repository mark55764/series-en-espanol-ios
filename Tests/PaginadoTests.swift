import CoreText
import Foundation

@main
enum PaginadoTests {
    static func main() {
        let font = CTFontCreateUIFontForLanguage(.emphasizedSystem, 76, nil)!
        let attributes = [NSAttributedString.Key(kCTFontAttributeName as String): font]
        func width(_ text: String) -> CGFloat {
            let string = NSAttributedString(string: text, attributes: attributes)
            return CGFloat(CTLineGetTypographicBounds(CTLineCreateWithAttributedString(string as CFAttributedString),
                                                      nil, nil, nil))
        }

        let dialogue = "¿Dónde estás? Estoy en la estación con Tomás y te estoy esperando."
        let lineWidth = width("¿Dónde estás? ") + 1
        func pages(_ text: String) -> [String] {
            SubtitlePagination.pages(for: text, font: font, width: lineWidth)
        }
        let output = pages(dialogue)
        precondition(output.count > 1)
        precondition(output.first?.components(separatedBy: "\n").first == "¿Dónde estás?")
        for page in output {
            let lines = page.components(separatedBy: "\n")
            precondition((1...2).contains(lines.count))
            precondition(lines.allSatisfy { !$0.isEmpty && width($0) <= lineWidth + 1 })
        }
        precondition(output.joined(separator: "\n").split(whereSeparator: \.isWhitespace)
                     == dialogue.split(whereSeparator: \.isWhitespace))
        precondition(pages(" \n\t").isEmpty)
        precondition(pages("Aquí\r\nAllí\nAllá") == ["Aquí\nAllí", "Allá"])

        // Todas estas réplicas caben físicamente en un renglón.
        let replies = "Sí. No. Ya. ¿Sí?¿Sí?¡Sí!«¡Vale!». Bien."
        let wide = width(replies) + 1
        let paired = SubtitlePagination.pages(for: replies, font: font, width: wide)
        precondition(paired == ["Sí.\nNo.", "Ya.\n¿Sí?", "¿Sí?\n¡Sí!", "«¡Vale!».\nBien."])
        let onePerPage = SubtitlePagination.pages(for: replies, font: font, width: wide, maxLines: 1)
        precondition(onePerPage == ["Sí.", "No.", "Ya.", "¿Sí?", "¿Sí?", "¡Sí!", "«¡Vale!».", "Bien."])
        precondition(SubtitlePagination.pages(for: "sí. no. vení. ya.", font: font, width: wide)
                     == ["sí.\nno.", "vení.\nya."])
        precondition(SubtitlePagination.pages(for: "«sí.» no.", font: font, width: wide) == ["«sí.»\nno."])
        precondition(SubtitlePagination.singleSentence(in: replies) == nil)
        precondition(SubtitlePagination.singleSentence(in: "Sí.\nSí.") == nil)
        precondition(SubtitlePagination.singleSentence(in: "  “¡Ya!”  ") == "“¡Ya!”")
        precondition(SubtitlePagination.singleSentence(in: "   ") == nil)

        let asides = "«¿Quién?», preguntó el Sr. J. R. Pérez."
        let price = "La Dra. Wu pagó 3.50 euros."
        precondition(SubtitlePagination.singleSentence(in: asides) == asides)
        precondition(SubtitlePagination.singleSentence(in: price) == price)
        precondition(SubtitlePagination.pages(for: asides + " " + price, font: font, width: wide * 2)
                     == [asides + "\n" + price])
        precondition(SubtitlePagination.pages(for: "「好。」「好！」真的？好。", font: font, width: wide)
                     == ["「好。」\n「好！」", "真的？\n好。"])

        let narrow = SubtitlePagination.pages(for: dialogue, font: font, width: width("Dónde") + 1, maxLines: 1)
        precondition(narrow.count > 2 && narrow.allSatisfy { !$0.contains("\n") })
        precondition(narrow.joined().filter { !$0.isWhitespace } == dialogue.filter { !$0.isWhitespace })

        let chinese = "今天晚上我们一起去火车站接他好不好？"
        let longWord = "anticonstitucionalísimamente"
        for source in [chinese, longWord] {
            precondition(pages(source).joined().filter { !$0.isWhitespace } == source)
        }

        let emoji = "👩🏽‍💻"
        let small = SubtitlePagination.pages(for: emoji + emoji + "a\u{301}", font: font, width: 1)
        precondition(small == [emoji + "\n" + emoji, "a\u{301}"])

        let largerFont = CTFontCreateCopyWithAttributes(font, 106, nil, nil)
        let paragraph = Array(repeating: dialogue, count: 4).joined(separator: " ")
        precondition(SubtitlePagination.pages(for: paragraph, font: largerFont, width: 1184).count
                     > SubtitlePagination.pages(for: paragraph, font: font, width: 1184).count)
    }
}
