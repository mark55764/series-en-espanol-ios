/// Presenta las frases terminadas en orden y deja tiempo para leer cada página.
struct SubtitlePresentation {
    typealias Instant = ContinuousClock.Instant

    struct Line {
        let text: String
        let original: String
        let isFinal: Bool
    }

    struct Layout {
        var pages: [String]
        let original: String
    }

    typealias Paginator = (Line) -> Layout

    private var current: Line?
    // Dos pilas forman una cola: cada frase pasa una sola vez de llegadas a lectura.
    private var incoming: [Line] = []
    private var readyToRead: [Line] = []
    private var layout = Layout(pages: [], original: "")
    private var consumedCharacters = 0
    private var index = 0
    private var readUntil: Instant?
    private var clearAt: Instant?

    var text: String { layout.pages.isEmpty ? "" : layout.pages[index] }
    var original: String { layout.original }
    var isReadingFinal: Bool { readUntil != nil }
    var nextChange: Instant? { readUntil ?? clearAt }

    mutating func clearVisibleDraft() -> Bool {
        guard current?.isFinal == false else { return false }
        self = SubtitlePresentation()
        return true
    }

    mutating func receive(_ line: Line, at now: Instant, hold: Double, paginate: Paginator) {
        if isReadingFinal {
            if line.isFinal { incoming.append(line) }
            return
        }
        start(line, at: now, hold: hold, paginate: paginate)
    }

    mutating func advance(at now: Instant, hold: Double, paginate: Paginator) {
        if let readUntil, now >= readUntil {
            if index + 1 < layout.pages.count {
                consumedCharacters += Self.nonWhitespaceCount(text)
                index += 1
                schedulePage(at: now, hold: hold)
                return
            }
            if readyToRead.isEmpty {
                swap(&incoming, &readyToRead)
                readyToRead.reverse()
            }
            if let next = readyToRead.popLast() {
                start(next, at: now, hold: hold, paginate: paginate)
                return
            }
            self.readUntil = nil
        }
        if let clearAt, now >= clearAt { self = SubtitlePresentation() }
    }

    /// Busca en las nuevas páginas el inicio de la que se estaba leyendo.
    mutating func resize(at now: Instant, hold: Double, paginate: Paginator) {
        guard let current else { return }
        let previousPage = text
        layout = paginate(current)
        guard !layout.pages.isEmpty else {
            self = SubtitlePresentation()
            return
        }
        index = 0
        if current.isFinal {
            var remaining = consumedCharacters
            while index + 1 < layout.pages.count {
                let count = Self.nonWhitespaceCount(layout.pages[index])
                guard remaining >= count else { break }
                remaining -= count
                index += 1
            }
            // Si el nuevo renglón abarca texto ya leído, comenzar en el primer carácter pendiente.
            let rest = layout.pages[index].drop { character in
                if character.isWhitespace { return true }
                guard remaining > 0 else { return false }
                remaining -= 1
                return true
            }
            layout.pages[index] = String(rest)
        } else {
            index = layout.pages.count - 1
        }
        guard previousPage != text else { return }
        schedulePage(at: now, hold: hold)
    }

    private mutating func start(_ line: Line, at now: Instant, hold: Double, paginate: Paginator) {
        layout = paginate(line)
        guard !layout.pages.isEmpty else {
            self = SubtitlePresentation()
            return
        }
        current = line
        consumedCharacters = 0
        index = line.isFinal ? 0 : layout.pages.count - 1
        schedulePage(at: now, hold: hold)
    }

    private mutating func schedulePage(at now: Instant, hold: Double) {
        let reading = max(1.2, Double(text.count) / 16)
        readUntil = current?.isFinal == true ? now + .seconds(reading) : nil
        clearAt = max(readUntil ?? now, now + .seconds(max(1, hold)))
    }

    private static func nonWhitespaceCount(_ text: String) -> Int {
        text.reduce(0) { $0 + ($1.isWhitespace ? 0 : 1) }
    }
}
