/// Programa solo el borrador más reciente. Las frases terminadas se traducen por separado.
struct SubtitleDrafts {
    enum Next: Equatable {
        case idle
        case wait(until: ContinuousClock.Instant)
        case translate(String)
    }

    private(set) var revision = 0
    private var pending: String?
    private var lastSubmitted: String?
    private var eligibleAfter: ContinuousClock.Instant?

    mutating func receive(_ text: String) {
        pending = text == lastSubmitted ? nil : text
    }

    /// Invalida también los resultados de borradores que el traductor ya estaba procesando.
    mutating func discard() {
        revision += 1
        pending = nil
        lastSubmitted = nil
    }

    mutating func displayedFinal(at now: ContinuousClock.Instant) {
        eligibleAfter = now.advanced(by: .milliseconds(1200))
    }

    mutating func next(at now: ContinuousClock.Instant) -> Next {
        guard let text = pending else { return .idle }
        if let deadline = eligibleAfter, now < deadline {
            return .wait(until: deadline)
        }
        pending = nil
        lastSubmitted = text
        eligibleAfter = now.advanced(by: .milliseconds(600))
        return .translate(text)
    }
}
