@main
enum PresentacionSubtitulosTests {
    static func main() {
        let start = ContinuousClock.now
        let line = SubtitlePresentation.Line(text: "una frase larga", original: "a long line", isFinal: true)
        let draft = SubtitlePresentation.Line(text: "borrador largo", original: "draft", isFinal: false)
        let paginate: SubtitlePresentation.Paginator = { line in
            .init(pages: line.text.split(separator: " ").map(String.init), original: line.original)
        }
        var view = SubtitlePresentation()

        view.receive(draft, at: start, hold: 4, paginate: paginate)
        precondition(view.text == "largo" && !view.isReadingFinal)
        precondition(view.clearVisibleDraft())
        precondition(view.text.isEmpty && view.nextChange == nil)
        view.receive(draft, at: start, hold: 4, paginate: paginate)
        view.receive(line, at: start, hold: 4, paginate: paginate)
        precondition(view.text == "una" && view.original == "a long line")
        view.receive(draft, at: start, hold: 4, paginate: paginate)
        precondition(view.text == "una" && view.isReadingFinal)
        view.advance(at: start + .seconds(1), hold: 4, paginate: paginate)
        precondition(view.text == "una")

        // Llegan varias frases, incluso dos con el mismo texto y distinto original.
        let burst = [("primera", "first"), ("otra vez", "again"), ("otra vez", "once more")]
        for (text, original) in burst {
            view.receive(.init(text: text, original: original, isFinal: true), at: start, hold: 4, paginate: paginate)
        }
        precondition(!view.clearVisibleDraft())
        for expected in ["frase", "larga", "primera"] {
            view.advance(at: view.nextChange!, hold: 4, paginate: paginate)
            precondition(view.text == expected && view.isReadingFinal)
        }
        // Una nueva llegada durante la lectura de la cola va al final.
        view.receive(.init(text: "última", original: "last", isFinal: true), at: view.nextChange!,
                     hold: 4, paginate: paginate)
        for (text, original) in [("otra", "again"), ("vez", "again"), ("otra", "once more"),
                                 ("vez", "once more"), ("última", "last")] {
            view.receive(draft, at: view.nextChange!, hold: 4, paginate: paginate)
            view.advance(at: view.nextChange!, hold: 4, paginate: paginate)
            precondition(view.text == text && view.original == original && view.isReadingFinal)
        }
        view.advance(at: view.nextChange!, hold: 4, paginate: paginate)
        precondition(view.text == "última" && !view.isReadingFinal)
        precondition(!view.clearVisibleDraft())
        view.advance(at: view.nextChange!, hold: 4, paginate: paginate)
        precondition(view.text.isEmpty && view.original.isEmpty && view.nextChange == nil)

        // Pausar o detener la sesión reinicia la presentación con frases en espera.
        view.receive(line, at: start, hold: 2, paginate: paginate)
        view.receive(line, at: start, hold: 2, paginate: paginate)
        let oldDeadline = view.nextChange!
        view = SubtitlePresentation()
        view.advance(at: oldDeadline, hold: 2, paginate: paginate)
        precondition(view.text.isEmpty && view.nextChange == nil)

        // La letra puede cambiar cuando ya se leyó una parte de una frase.
        view.receive(line, at: start, hold: 2, paginate: paginate)
        view.advance(at: view.nextChange!, hold: 2, paginate: paginate)
        precondition(view.text == "frase")
        view.resize(at: start + .seconds(2), hold: 2) { .init(pages: ["una", "frase\nlarga"], original: $0.original) }
        precondition(view.text == "frase\nlarga" && view.original == "a long line")
        view.advance(at: view.nextChange!, hold: 2, paginate: paginate)
        view.receive(draft, at: start + .seconds(4), hold: 2, paginate: paginate)
        precondition(view.text == "largo" && !view.isReadingFinal)

        // Al activar el original se redistribyen los renglones sin repetir el tramo leído.
        view.receive(line, at: start, hold: 2, paginate: paginate)
        view.advance(at: view.nextChange!, hold: 2, paginate: paginate)
        view.receive(.init(text: "siguiente", original: "next", isFinal: true),
                     at: start + .seconds(2), hold: 2, paginate: paginate)
        view.resize(at: start + .seconds(2), hold: 2) { line in
            .init(pages: ["una frase", "larga"], original: line.original)
        }
        precondition(view.text == "frase")
        let deadline = view.nextChange
        view.resize(at: start + .seconds(2), hold: 2, paginate: paginate)
        precondition(view.text == "frase" && view.nextChange == deadline)
        view.advance(at: view.nextChange!, hold: 2, paginate: paginate)
        precondition(view.text == "larga")
        view.advance(at: view.nextChange!, hold: 2, paginate: paginate)
        precondition(view.text == "siguiente")
        view = SubtitlePresentation()

        // Una página larga conserva su tiempo de lectura aunque el ajuste de borrado sea corto.
        let long = String(repeating: "x", count: 64)
        view.receive(.init(text: long, original: "", isFinal: true), at: start, hold: 2) { .init(pages: [$0.text], original: $0.original) }
        precondition(view.nextChange == start + .seconds(4))
        view.advance(at: view.nextChange!, hold: 2, paginate: paginate)
        precondition(view.text.isEmpty && view.nextChange == nil)
    }
}
