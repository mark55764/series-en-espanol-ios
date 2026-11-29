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
        precondition(SubtitleTranslationContext(previousOriginal: nil, previousSpanish: nil, current: "He did.") == nil)
    }
}
