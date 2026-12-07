import Foundation

@main
enum ContextoTraduccionTests {
    static func main() {
        let context = SubtitleTranslationContext(previousOriginal: "Did Luis call?",
                                                 previousSpanish: "¿Llamó Luis?",
                                                 current: "He did.")!
        // Una traducción anterior puede cambiar de orden o fundirse con el turno nuevo.
        precondition(context.currentTranslation(in: "¿Llamó Luis?\nSí, llamó.") == "Sí, llamó.")
        precondition(context.currentTranslation(in: "¿Llamó Luis? Sí, llamó.") == nil)
        precondition(context.currentTranslation(in: "Sí, llamó.\n¿Llamó Luis?") == nil)
        precondition(context.currentTranslation(in: "¿Llamó Luis?\nSí, llamó.\nOtra frase.") == nil)

        let marked = context.attributedText
        let previous = marked.runs.first!.attributes
        let current = marked.runs.last!.attributes
        let translated = AttributedString("¿Llamó Luis?", attributes: previous)
            + AttributedString(" ")
            + AttributedString("Sí, llamó.", attributes: current)
        precondition(context.currentTranslation(in: translated) == "Sí, llamó.")
        precondition(context.currentTranslation(in: AttributedString("Sí, llamó.")) == nil)
        precondition(context.currentTranslation(in: translated + AttributedString(" ¡Vení!")) == nil)
        // Una marca desplazada solía traer al turno nuevo parte de la pregunta en chino.
        let mandarin = SubtitleTranslationContext(previousOriginal: "小林不是付了十二元吗？",
                                                  previousSpanish: "¿No pagó Lin los 12 yuanes?",
                                                  current: "他只付了两元。")!
        let answer = "Solo pagó dos."
        let misaligned = AttributedString("¿No pagó Lin", attributes: previous)
            + AttributedString(" los 12 yuanes? " + answer, attributes: current)
        precondition(mandarin.currentTranslation(in: misaligned) == nil)

        let harmless = AttributedString("¿ NO PAGÓ", attributes: previous)
            + AttributedString("\u{a0}")
            + AttributedString("Lin los 12 yuanes ?", attributes: previous)
            + AttributedString("\n")
            + AttributedString(answer, attributes: current)
        precondition(mandarin.currentTranslation(in: harmless) == answer)
        precondition(mandarin.currentTranslation(in: "¿ NO PAGÓ  Lin los 12 yuanes ?\n" + answer) == answer)

        for changed in ["¿Pagó Lin los 12 yuanes?", "¿No pagó Ling los 12 yuanes?",
                        "¿No pagó Lin los 21 yuanes?", "¿No pago Lin los 12 yuanes?",
                        "No pagó Lin los 12 yuanes.", "¿No, pagó Lin los 12 yuanes?"] {
            let aligned = AttributedString(changed, attributes: previous)
                + AttributedString("\n")
                + AttributedString(answer, attributes: current)
            precondition(mandarin.currentTranslation(in: aligned) == nil)
            precondition(mandarin.currentTranslation(in: changed + "\n" + answer) == nil)
        }
        let negation = SubtitleTranslationContext(previousOriginal: "他来了。", previousSpanish: "Vino.",
                                                  current: "他没来。")!
        let echo = AttributedString("Vino.", attributes: previous)
            + AttributedString("\n")
            + AttributedString("Vino.", attributes: current)
        precondition(negation.currentTranslation(in: echo) == nil)
        precondition(negation.currentTranslation(in: "Vino.\nVino.") == nil)
        precondition(negation.currentTranslation(in: "Vino.\nNo vino.") == "No vino.")
        let repetition = SubtitleTranslationContext(previousOriginal: "他来了。", previousSpanish: "Vino.",
                                                    current: "他来了。")!
        precondition(repetition.currentTranslation(in: echo) == "Vino.")
        precondition(SubtitleTranslationContext(previousOriginal: nil, previousSpanish: nil, current: "He did.") == nil)
    }
}
