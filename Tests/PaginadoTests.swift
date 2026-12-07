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
