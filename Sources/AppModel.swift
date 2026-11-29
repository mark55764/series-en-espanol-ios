import AVFoundation
import Speech
import SwiftUI
import Translation
import UIKit

struct HistoryItem: Identifiable, Equatable {
    let id = UUID()
    let original: String
    let spanish: String
    let date: Date
}

enum ListeningPhase: Equatable {
    case idle
    case starting
    case listening
    case paused
}

enum PreparationState: Equatable {
    case checking
    case ready
    case needed(String)
    case working(String)
    case unsupported(String)
    case failed(String)
}

@MainActor
final class AppModel: ObservableObject {
    private enum Keys {
        static let language = "idioma"
        static let fontScale = "tamanoLetra"
        static let showOriginal = "mostrarOriginal"
        static let holdSeconds = "segundosEnPantalla"
        static let liveDrafts = "traducirMientrasHablan"
        static let dubbingEnabled = "doblajeEnEspanol"
    }

    private struct Job {
        let seq: Int
        let text: String
        let isFinal: Bool
        let recognizedAt: ContinuousClock.Instant
        let previousOriginal: String?
    }

    // MARK: - Ajustes

    @Published var language: EpisodeLanguage {
        didSet {
            guard language != oldValue else { return }
            defaults.set(language.rawValue, forKey: Keys.language)
            languageChanged()
        }
    }

    @Published var fontScale: Double {
        didSet {
            defaults.set(fontScale, forKey: Keys.fontScale)
            refreshOverlay()
        }
    }

    @Published var showOriginal: Bool {
        didSet {
            defaults.set(showOriginal, forKey: Keys.showOriginal)
            refreshOverlay()
        }
    }

    @Published var holdSeconds: Double {
        didSet { defaults.set(holdSeconds, forKey: Keys.holdSeconds) }
    }

    @Published var liveDrafts: Bool {
        didSet { defaults.set(liveDrafts, forKey: Keys.liveDrafts) }
    }

    @Published var dubbingEnabled: Bool {
        didSet {
            defaults.set(dubbingEnabled, forKey: Keys.dubbingEnabled)
            if !dubbingEnabled { dubbing.stop() }
        }
    }

    // MARK: - Estado

    @Published private(set) var phase: ListeningPhase = .idle {
        didSet { refreshOverlay() }
    }
    @Published private(set) var status = "Tocá Empezar y poné el episodio en DramaBox."
    @Published private(set) var level: Float = 0
    @Published private(set) var spanishLine = ""
    @Published private(set) var originalLine = ""
    @Published private(set) var history: [HistoryItem] = []
    @Published private(set) var preparation: PreparationState = .checking
    @Published private(set) var downloadProgress: Double?
    @Published var translationConfig: TranslationSession.Configuration?

    let pip = SubtitlePiP()
    private let engine = LiveEngine()
    private let translator = LiveTranslator()
    private let synthesizer = AVSpeechSynthesizer()
    private let dubbing = SpanishDubbing()
    private let defaults = UserDefaults.standard

    private var sequence = 0
    private var lastShownSequence = 0
    private var generation = 0
    private var finalQueue: [Job] = []
    private var pendingDraft: Job?
    private var previousFinal: (text: String, time: ContinuousClock.Instant)?
    private var isTranslating = false
    private var draftText: String?
    private var draftTimer: Task<Void, Never>?
    private var lastDraftTime = Date.distantPast
    private var lastDraftText = ""
    private var lastFinalShown = Date.distantPast
    private var clearTask: Task<Void, Never>?
    private var progressTask: Task<Void, Never>?
    private var translationProblem = false

    init() {
        let stored = UserDefaults.standard
        language = EpisodeLanguage(rawValue: stored.string(forKey: Keys.language) ?? "") ?? .chino
        fontScale = stored.object(forKey: Keys.fontScale) as? Double ?? 1.0
        showOriginal = stored.object(forKey: Keys.showOriginal) as? Bool ?? true
        holdSeconds = stored.object(forKey: Keys.holdSeconds) as? Double ?? 5
        liveDrafts = stored.object(forKey: Keys.liveDrafts) as? Bool ?? true
        dubbingEnabled = stored.bool(forKey: Keys.dubbingEnabled)

        dubbing.onSpeakingChanged = { [weak self] speaking in
            self?.engine.setDubbingActive(speaking)
        }
        dubbing.onMessage = { [weak self] message in
            self?.status = message
        }
        engine.onUpdate = { [weak self] update in
            self?.handle(update)
        }
        engine.onError = { [weak self] message in
            self?.status = message
        }
        engine.onLevel = { [weak self] value in
            self?.level = value
        }
        pip.onSetPlaying = { [weak self] playing in
            self?.pipSetPlaying(playing)
        }
        pip.onMessage = { [weak self] message in
            self?.status = message
        }
        refreshOverlay()
        Task { await refreshPreparation() }
    }

    var isRunning: Bool { phase == .listening || phase == .paused }

    var isPreparing: Bool {
        if case .working = preparation { return true }
        return false
    }

    // MARK: - Preparar idiomas

    /// Revisa si la voz y la traducción ya están en el iPhone.
    func refreshPreparation() async {
        if isPreparing { return }
        let lang = language
        guard let locale = await LanguageResolver.speechLocale(for: lang) else {
            preparation = .unsupported("Este iPhone no tiene reconocimiento de voz en \(lang.name). Revisá que tenga iOS 26 o más nuevo.")
            return
        }
        let speechReady = await LanguageResolver.isSpeechInstalled(locale)
        let source = await LanguageResolver.translationSource(for: lang)
        let target = await LanguageResolver.spanish()
        let availability = await LanguageAvailability().status(from: source, to: target)
        guard lang == language, !isPreparing else { return }

        var translationReady = false
        switch availability {
        case .installed:
            translationReady = true
        case .supported:
            translationReady = false
        case .unsupported:
            preparation = .unsupported("El traductor del iPhone no traduce de \(lang.name) a español.")
            return
        @unknown default:
            translationReady = false
        }

        if speechReady && translationReady {
            preparation = .ready
        } else {
            var missing: [String] = []
            if !speechReady { missing.append("la voz en \(lang.name)") }
            if !translationReady { missing.append("la traducción \(lang.name)–español") }
            preparation = .needed("Falta descargar " + missing.joined(separator: " y ") + ". Tocá acá con Wi-Fi.")
        }
    }

    /// Descarga la voz del idioma del episodio y la traducción al español (una sola vez).
    func prepare() {
        guard !isPreparing else { return }
        Task { await runPreparation() }
    }

    private func runPreparation() async {
        let lang = language
        preparation = .working("Buscando el idioma…")
        guard let locale = await LanguageResolver.speechLocale(for: lang) else {
            preparation = .unsupported("Este iPhone no tiene reconocimiento de voz en \(lang.name).")
            return
        }
        if !(await LanguageResolver.isSpeechInstalled(locale)) {
            preparation = .working("Descargando la voz en \(lang.name)…")
            do {
                try await LiveEngine.installSpeechAssets(for: locale) { [weak self] progress in
                    self?.watch(progress)
                }
                stopWatching()
            } catch {
                stopWatching()
                preparation = .failed("No se pudo descargar la voz en \(lang.name): \(error.localizedDescription) Revisá el Wi-Fi y probá de nuevo.")
                return
            }
        }

        let source = await LanguageResolver.translationSource(for: lang)
        let target = await LanguageResolver.spanish()
        let availability = await LanguageAvailability().status(from: source, to: target)
        switch availability {
        case .installed:
            preparation = .checking
            await refreshPreparation()
        case .unsupported:
            preparation = .unsupported("El traductor del iPhone no traduce de \(lang.name) a español.")
        default:
            preparation = .working("Descargando la traducción \(lang.name)–español. Aceptá el aviso del iPhone.")
            requestTranslationDownload(source: source, target: target)
        }
    }

    private func requestTranslationDownload(source: Locale.Language, target: Locale.Language) {
        if var config = translationConfig, config.source == source, config.target == target {
            config.invalidate()
            translationConfig = config
        } else {
            translationConfig = TranslationSession.Configuration(source: source, target: target)
        }
    }

    /// La pantalla llama a esto con la sesión de `.translationTask`, que muestra el aviso de descarga del iPhone.
    func runTranslationPreparation(_ session: TranslationSession) async {
        do {
            try await session.prepareTranslation()
            translator.reload()
            preparation = .checking
            await refreshPreparation()
            if preparation == .ready {
                translationProblem = false
                status = isRunning ? "Listo: ya traduce al español." : "Listo. Tocá Empezar."
            }
        } catch {
            preparation = .failed("No se pudo descargar la traducción: \(error.localizedDescription) Probá de nuevo con Wi-Fi.")
        }
    }

    private func watch(_ progress: Progress) {
        progressTask?.cancel()
        downloadProgress = 0
        progressTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.downloadProgress = progress.fractionCompleted
                try? await Task.sleep(nanoseconds: 300_000_000)
            }
        }
    }

    private func stopWatching() {
        progressTask?.cancel()
        progressTask = nil
        downloadProgress = nil
    }

    // MARK: - Escuchar

    func start() {
        guard phase == .idle else { return }
        Task {
            await startListening()
            if isRunning { pip.start() }
        }
    }

    func stop() {
        Task { await stopListening() }
    }

    func togglePause() {
        switch phase {
        case .listening: pause()
        case .paused: resume()
        default: break
        }
    }

    func pause() {
        guard phase == .listening else { return }
        engine.isPaused = true
        synthesizer.stopSpeaking(at: .immediate)
        pip.paused = true
        phase = .paused
        status = "En pausa. Tocá Seguir (o ▶ en la ventanita)."
        resetSubtitleState()
        refreshOverlay()
    }

    func resume() {
        guard phase == .paused else { return }
        engine.isPaused = false
        pip.paused = false
        phase = .listening
        status = "Escuchando el episodio."
        refreshOverlay()
    }

    func toggleFloatingWindow() {
        if pip.isActive {
            pip.stop()
            return
        }
        if phase == .idle {
            start()
        } else {
            pip.start()
        }
    }

    /// El iPhone dice una frase de prueba en el idioma del episodio para ver los subtítulos.
    func playSample() {
        Task {
            if phase == .idle { await startListening() }
            if phase == .paused { resume() }
            guard phase == .listening else { return }
            resetSubtitleState()
            let utterance = AVSpeechUtterance(string: language.samplePhrase)
            utterance.voice = AVSpeechSynthesisVoice(language: language.sampleVoice)
            utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.9
            utterance.volume = 1
            synthesizer.stopSpeaking(at: .immediate)
            synthesizer.speak(utterance)
            status = "Prueba: el iPhone dice una frase en \(language.name)…"
        }
    }

    private func startListening() async {
        guard phase == .idle else { return }
        phase = .starting
        status = "Pidiendo permiso del micrófono…"
        let micAllowed = await AVAudioApplication.requestRecordPermission()
        guard micAllowed else {
            phase = .idle
            status = "Sin permiso del micrófono. Activalo en Ajustes > Apps > Series en español > Micrófono."
            return
        }
        _ = await Self.requestSpeechAuthorization()

        let lang = language
        guard let locale = await LanguageResolver.speechLocale(for: lang) else {
            phase = .idle
            status = "Este iPhone no tiene reconocimiento de voz en \(lang.name)."
            return
        }
        if !(await LanguageResolver.isSpeechInstalled(locale)) {
            status = "Descargando la voz en \(lang.name) (solo la primera vez)…"
        } else {
            status = "Abriendo el micrófono…"
        }

        let source = await LanguageResolver.translationSource(for: lang)
        let target = await LanguageResolver.spanish()
        translator.configure(source: source, target: target)
        let availability = await LanguageAvailability().status(from: source, to: target)
        var translationReady = false
        if case .installed = availability { translationReady = true }

        resetSubtitleState()
        do {
            try await engine.start(locale: locale)
        } catch {
            phase = .idle
            status = "No pude empezar a escuchar: \(error.localizedDescription)"
            return
        }
        dubbing.sessionDidStart()
        phase = .listening
        engine.isPaused = false
        pip.paused = false
        pip.startRefreshing()
        translationProblem = !translationReady
        if translationReady {
            status = "Escuchando. Poné el episodio en DramaBox con el parlante."
        } else {
            status = "Escuchando, pero falta la traducción al español. Aceptá la descarga del iPhone."
            if case .supported = availability {
                requestTranslationDownload(source: source, target: target)
            }
        }
        refreshOverlay()
        Task { await refreshPreparation() }
    }

    private func stopListening() async {
        guard phase != .idle else { return }
        synthesizer.stopSpeaking(at: .immediate)
        phase = .idle
        resetSubtitleState()
        await engine.stop()
        pip.paused = true
        level = 0
        status = "Detenido. Tocá Empezar para seguir."
        refreshOverlay()
    }

    private func restart() async {
        guard isRunning else { return }
        await stopListening()
        await startListening()
    }

    private func pipSetPlaying(_ playing: Bool) {
        if playing {
            switch phase {
            case .paused: resume()
            case .idle: start()
            default: break
            }
        } else if phase == .listening {
            pause()
        }
    }

    private func languageChanged() {
        resetSubtitleState()
        synthesizer.stopSpeaking(at: .immediate)
        engine.isPaused = true
        preparation = .checking
        Task {
            await refreshPreparation()
            await restart()
        }
    }

    nonisolated private static func requestSpeechAuthorization() async -> SFSpeechRecognizerAuthorizationStatus {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
    }

    // MARK: - Subtítulos (uno por vez, en orden)

    private func handle(_ update: LiveEngine.Update) {
        guard phase == .listening, !engine.isPaused else { return }
        let text = update.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if update.isFinal {
            draftText = nil
            draftTimer?.cancel()
            draftTimer = nil
            pendingDraft = nil
            lastDraftText = ""
            sequence += 1
            let now = ContinuousClock.now
            let previous = previousFinal.flatMap { $0.time.duration(to: now) <= .seconds(20) ? $0.text : nil }
            finalQueue.append(Job(seq: sequence, text: text, isFinal: true,
                                  recognizedAt: now, previousOriginal: previous))
            previousFinal = (text, now)
            pump()
        } else if liveDrafts, text.count >= 2 {
            queueDraft(text)
        }
    }

    /// Traduce lo que se está diciendo como mucho cada 0,6 s, y deja cada frase terminada al menos 1,2 s.
    private func queueDraft(_ text: String) {
        draftText = text
        let now = Date()
        let wait = max(0.6 - now.timeIntervalSince(lastDraftTime), 1.2 - now.timeIntervalSince(lastFinalShown))
        if wait <= 0 {
            flushDraft()
        } else if draftTimer == nil {
            draftTimer = Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
                guard !Task.isCancelled else { return }
                self?.draftTimer = nil
                self?.flushDraft()
            }
        }
    }

    private func flushDraft() {
        guard let text = draftText else { return }
        draftText = nil
        guard text != lastDraftText else { return }
        lastDraftText = text
        lastDraftTime = Date()
        sequence += 1
        pendingDraft = Job(seq: sequence, text: text, isFinal: false,
                           recognizedAt: .now, previousOriginal: nil)
        pump()
    }

    /// Una traducción por vez: primero las frases terminadas, después la más nueva que se está diciendo.
    private func pump() {
        guard !isTranslating else { return }
        let job: Job
        if !finalQueue.isEmpty {
            job = finalQueue.removeFirst()
        } else if let draft = pendingDraft {
            job = draft
            pendingDraft = nil
        } else {
            return
        }
        isTranslating = true
        let currentGeneration = generation
        let priorTranslation = history.first.flatMap { $0.original == job.previousOriginal ? $0.spanish : nil }
        Task { [weak self] in
            guard let self else { return }
            var spanish: String?
            var failure: String?
            do {
                spanish = try await self.translator.translate(job.text, previousOriginal: job.previousOriginal,
                                                               previousSpanish: priorTranslation)
            } catch {
                failure = error.localizedDescription
            }
            guard currentGeneration == self.generation else { return }
            self.isTranslating = false
            self.show(job, spanish: spanish, failure: failure)
            self.pump()
        }
    }

    private func show(_ job: Job, spanish: String?, failure: String?) {
        let translated = spanish?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if job.isFinal {
            addToHistory(original: job.text, spanish: translated)
            if dubbingEnabled, phase == .listening, !translated.isEmpty {
                dubbing.enqueueFinal(translated, recognizedAt: job.recognizedAt)
            }
        }
        // Nunca mostrar algo más viejo que lo que ya está en pantalla.
        guard job.seq > lastShownSequence else { return }
        lastShownSequence = job.seq
        if translated.isEmpty {
            spanishLine = job.text
            if !translationProblem {
                translationProblem = true
                status = "No se pudo traducir (\(failure ?? "sin respuesta")). Muestro el original. Tocá Preparar \(language.name) y español."
            }
        } else {
            spanishLine = translated
            if translationProblem {
                translationProblem = false
                status = "Escuchando el episodio."
            }
        }
        originalLine = job.text
        if job.isFinal { lastFinalShown = Date() }
        scheduleClear()
        refreshOverlay()
    }

    private func scheduleClear() {
        clearTask?.cancel()
        let hold = max(1, holdSeconds)
        clearTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(hold * 1_000_000_000))
            guard !Task.isCancelled, let self else { return }
            self.spanishLine = ""
            self.originalLine = ""
            self.refreshOverlay()
        }
    }

    private func resetSubtitleState() {
        generation += 1
        dubbing.stop()
        previousFinal = nil
        finalQueue.removeAll()
        pendingDraft = nil
        draftText = nil
        draftTimer?.cancel()
        draftTimer = nil
        lastDraftText = ""
        isTranslating = false
        lastShownSequence = sequence
        clearTask?.cancel()
        clearTask = nil
        spanishLine = ""
        originalLine = ""
    }

    // MARK: - Historial

    private func addToHistory(original: String, spanish: String) {
        history.insert(HistoryItem(original: original, spanish: spanish, date: Date()), at: 0)
        if history.count > 200 {
            history.removeLast(history.count - 200)
        }
    }

    func copyHistory() {
        guard !history.isEmpty else { return }
        let text = history.reversed().map { item in
            item.spanish.isEmpty ? item.original : "\(item.spanish)\n(\(item.original))"
        }.joined(separator: "\n\n")
        UIPasteboard.general.string = text
        status = "Copié el historial."
    }

    func clearHistory() {
        history.removeAll()
    }

    // MARK: - Ventanita

    private var overlayStatus: String {
        switch phase {
        case .idle: return "Tocá Empezar en Series en español"
        case .starting: return "Preparando…"
        case .listening: return "Escuchando en \(language.name)…"
        case .paused: return "En pausa · tocá ▶ para seguir"
        }
    }

    func refreshOverlay() {
        let original = originalLine == spanishLine ? "" : originalLine
        pip.render(SubtitleFrame(spanish: spanishLine,
                                 original: original,
                                 status: overlayStatus,
                                 showOriginal: showOriginal,
                                 fontScale: fontScale))
    }
}
