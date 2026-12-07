/// Presenta las frases terminadas en orden y deja tiempo para leer cada página.
struct SubtitlePresentation {
    typealias Instant = ContinuousClock.Instant

    struct Line {
        let text: String
        let original: String
        let isFinal: Bool
    }

    private var current: Line?
    // Dos pilas forman una cola: cada frase pasa una sola vez de llegadas a lectura.
    private var incoming: [Line] = []
    private var readyToRead: [Line] = []
    private var pages: [String] = []
    private var index = 0
    private var readUntil: Instant?
    private var clearAt: Instant?

    var text: String { pages.isEmpty ? "" : pages[index] }
    var original: String { current?.original ?? "" }
    var isReadingFinal: Bool { readUntil != nil }
    var nextChange: Instant? { readUntil ?? clearAt }

    mutating func clearVisibleDraft() -> Bool {
        guard current?.isFinal == false else { return false }
        self = SubtitlePresentation()
        return true
    }

    mutating func receive(_ line: Line, at now: Instant, hold: Double, paginate: (String) -> [String]) {
        if isReadingFinal {
            if line.isFinal { incoming.append(line) }
            return
        }
        start(line, at: now, hold: hold, paginate: paginate)
    }

    mutating func advance(at now: Instant, hold: Double, paginate: (String) -> [String]) {
        if let readUntil, now >= readUntil {
            if index + 1 < pages.count {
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
    mutating func resize(at now: Instant, hold: Double, paginate: (String) -> [String]) {
        guard let current else { return }
        let offset = pages.prefix(index).reduce(0) { $0 + Self.nonWhitespaceCount($1) }
        pages = paginate(current.text)
        guard !pages.isEmpty else {
            self = SubtitlePresentation()
            return
        }
        index = 0
        if current.isFinal {
            var end = Self.nonWhitespaceCount(pages[index])
            while end <= offset && index + 1 < pages.count {
                index += 1
                end += Self.nonWhitespaceCount(pages[index])
            }
        } else {
            index = pages.count - 1
        }
        schedulePage(at: now, hold: hold)
    }

    private mutating func start(_ line: Line, at now: Instant, hold: Double, paginate: (String) -> [String]) {
        pages = paginate(line.text)
        guard !pages.isEmpty else {
            self = SubtitlePresentation()
            return
        }
        current = line
        index = line.isFinal ? 0 : pages.count - 1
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
