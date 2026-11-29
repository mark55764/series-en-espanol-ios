import AVFoundation

/// Lee las traducciones terminadas por la misma sesión de audio que usa el micrófono.
@MainActor
final class SpanishDubbing: NSObject, AVSpeechSynthesizerDelegate {
    private struct Line {
        let text: String
        let recognizedAt: ContinuousClock.Instant
    }

    var onSpeakingChanged: ((Bool) -> Void)?
    var onMessage: ((String) -> Void)?

    private let synthesizer = AVSpeechSynthesizer()
    private var voice: AVSpeechSynthesisVoice?
    private var current: AVSpeechUtterance?
    private var pending: Line?
    private var watchdog: Task<Void, Never>?
    private var interrupted = false
    private var lastAcceptedTime = ContinuousClock.now
    private var interruptionObserver: NSObjectProtocol?

    override init() {
        super.init()
        synthesizer.usesApplicationAudioSession = true
        synthesizer.delegate = self
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            MainActor.assumeIsolated {
                self?.interrupted = type == .began
                self?.stop()
            }
        }
    }

    deinit {
        if let interruptionObserver { NotificationCenter.default.removeObserver(interruptionObserver) }
        watchdog?.cancel()
    }

    /// Una sesión nueva puede empezar aunque iOS nunca haya enviado el fin de una interrupción.
    func sessionDidStart() {
        stop()
        interrupted = false
    }

    func enqueueFinal(_ spanish: String, recognizedAt: ContinuousClock.Instant) {
        let text = spanish.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !interrupted, recognizedAt > lastAcceptedTime, !text.isEmpty else { return }
        lastAcceptedTime = recognizedAt
        pending = Line(text: text, recognizedAt: recognizedAt)
        playNext()
    }

    func stop() {
        lastAcceptedTime = .now
        pending = nil
        let wasSpeaking = current != nil
        current = nil
        watchdog?.cancel()
        watchdog = nil
        synthesizer.stopSpeaking(at: .immediate)
        if wasSpeaking { onSpeakingChanged?(false) }
    }

    /// A lo sumo una frase al parlante y la más reciente en espera.
    private func playNext() {
        guard current == nil, let line = pending else { return }
        pending = nil
        guard line.recognizedAt.duration(to: .now) <= .seconds(6) else { return }
        if voice == nil {
            let preferred = Locale.preferredLanguages.first { $0.split(separator: "-").first == "es" }
            voice = AVSpeechSynthesisVoice(language: preferred ?? "es")
                ?? AVSpeechSynthesisVoice.speechVoices().first { $0.language.split(separator: "-").first == "es" }
        }
        guard let voice else {
            onMessage?("El iPhone necesita una voz en español para leer las traducciones.")
            return
        }
        let utterance = AVSpeechUtterance(string: line.text)
        utterance.voice = voice
        current = utterance
        onSpeakingChanged?(true)
        // Si la voz no arranca, devolver el micrófono incluso sin un callback de iOS.
        armTimeout(for: utterance, seconds: 4)
        synthesizer.speak(utterance)
    }

    private func armTimeout(for utterance: AVSpeechUtterance, seconds: Int) {
        watchdog?.cancel()
        watchdog = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, let self, self.current === utterance else { return }
            self.synthesizer.stopSpeaking(at: .immediate)
            self.finished(utterance)
        }
    }

    private func finished(_ utterance: AVSpeechUtterance) {
        guard current === utterance else { return }
        watchdog?.cancel()
        watchdog = nil
        current = nil
        onSpeakingChanged?(false)
        playNext()
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in
            guard let self, self.current === utterance else { return }
            let words = utterance.speechString.split(whereSeparator: { $0.isWhitespace }).count
            self.armTimeout(for: utterance, seconds: min(45, max(8, 4 + words)))
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in self?.finished(utterance) }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in self?.finished(utterance) }
    }
}
