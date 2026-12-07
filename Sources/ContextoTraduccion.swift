import Foundation

/// Contexto de una sola intervención previa. Las marcas identifican cada turno al traducir.
struct SubtitleTranslationContext {
    private enum CurrentTurn: CodableAttributedStringKey {
        typealias Value = Bool
        static let name = "io.github.mark55764.seriesenespanol.currentTurn"
    }

    private let previous: String
    private let previousSpanish: String
    private let current: String

    init?(previousOriginal: String?, previousSpanish: String?, current: String) {
        guard let previous = previousOriginal?.trimmingCharacters(in: .whitespacesAndNewlines),
              let spanish = previousSpanish?.trimmingCharacters(in: .whitespacesAndNewlines),
              !previous.isEmpty, !spanish.isEmpty, !current.isEmpty, previous.count <= 300,
              [previous, spanish, current].allSatisfy({ !$0.contains(where: \.isNewline) }) else { return nil }
        self.previous = previous
        self.previousSpanish = spanish
        self.current = current
    }

    var plainText: String { previous + "\n" + current }

    var attributedText: AttributedString {
        var priorLine = AttributedString(previous)
        priorLine[CurrentTurn.self] = false
        var currentLine = AttributedString(current)
        currentLine[CurrentTurn.self] = true
        return priorLine + AttributedString("\n") + currentLine
    }

    /// Si el traductor no conserva las marcas, exige que la línea previa siga completa y separada.
    func currentTranslation(in plain: String) -> String? {
        let lines = plain.split(whereSeparator: \.isNewline)
        guard lines.count == 2, matchesPrevious(String(lines[0])) else { return nil }
        return verifiedCurrent(String(lines[1]))
    }

    func currentTranslation(in aligned: AttributedString) -> String? {
        var previousPart = ""
        var currentPart = ""
        var readingCurrent = false
        for (isCurrent, range) in aligned.runs[CurrentTurn.self] {
            let fragment = String(aligned.characters[range])
            switch isCurrent {
            case false:
                guard !readingCurrent else { return nil }
                previousPart += fragment
            case true:
                if !readingCurrent {
                    guard matchesPrevious(previousPart) else { return nil }
                    readingCurrent = true
                }
                currentPart += fragment
            default:
                // El traductor puede dejar los espacios entre palabras sin marcar.
                guard fragment.allSatisfy(\.isWhitespace) else { return nil }
                if readingCurrent {
                    currentPart += fragment
                } else {
                    previousPart += fragment
                }
            }
        }
        return verifiedCurrent(currentPart)
    }

    private func verifiedCurrent(_ text: String) -> String? {
        guard let translation = Self.subtitle(text) else { return nil }
        // Si otra intervención reproduce exactamente la traducción anterior, comprobarla por sí sola.
        if current.trimmingCharacters(in: .whitespacesAndNewlines) != previous,
           Self.normalized(translation) == Self.normalized(previousSpanish) { return nil }
        return translation
    }

    private func matchesPrevious(_ text: String) -> Bool {
        guard let prior = Self.subtitle(text) else { return false }
        return Self.normalized(prior) == Self.normalized(previousSpanish)
    }

    /// Tolera diferencias de composición tipográfica, conservando los signos, las tildes y las cifras.
    private static func normalized(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
            .replacingOccurrences(of: "¿ ", with: "¿")
            .replacingOccurrences(of: "¡ ", with: "¡")
            .replacingOccurrences(of: " ?", with: "?")
            .replacingOccurrences(of: " !", with: "!")
            .replacingOccurrences(of: "…", with: "...")
    }

    private static func subtitle(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.contains(where: \.isNewline),
              trimmed.contains(where: { $0.isLetter || $0.isNumber }) else { return nil }
        return trimmed
    }
}
