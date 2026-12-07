import AVFoundation
import Speech
import SwiftUI
import Translation
import UIKit

struct HistoryItem: Identifiable, Equatable {
    let id = UUID()
    let original: String
    let spanish: String?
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
            guard fontScale != oldValue else { return }
            presentation.resize(at: .now, hold: holdSeconds, paginate: paginator)
            updatePresentation()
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
        didSet {
            defaults.set(liveDrafts, forKey: Keys.liveDrafts)
            if !liveDrafts {
                discardDrafts()
                if presentation.clearVisibleDraft() { updatePresentation() }
            }
        }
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
    private var drafts = SubtitleDrafts()
    private var draftTranslationTask: Task<Void, Never>?
    private var previousFinal: (text: String, time: ContinuousClock.Instant)?
    private var isTranslating = false
    private var draftTimer: Task<Void, Never>?
    private var presentation = SubtitlePresentation()
    private var pageTimer: Task<Void, Never>?
    private var pageDeadline: ContinuousClock.Instant?
    private var progressTask: Task<Void, Never>?
    private var translationNotice: String?

    init() {
        let stored = UserDefaults.standard
        language = EpisodeLanguage(rawValue: stored.string(forKey: Keys.language) ?? "") ?? .chino
        fontScale = stored.object(forKey: Keys.fontScale) as? Double ?? 1.0
        showOriginal = stored.bool(forKey: Keys.showOriginal)
        holdSeconds = stored.object(forKey: Keys.holdSeconds) as? Double ?? 5
        liveDrafts = stored.bool(forKey: Keys.liveDrafts)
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
                translationNotice = nil
                refreshOverlay()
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
        translationNotice = translationReady ? nil : "Prepará la traducción al español"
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
            discardDrafts()
            sequence += 1
            let now = ContinuousClock.now
            let previous = previousFinal.flatMap { $0.time.duration(to: now) <= .seconds(20) ? $0.text : nil }
            finalQueue.append(Job(seq: sequence, text: text, isFinal: true,
                                  recognizedAt: now, previousOriginal: previous))
            previousFinal = (text, now)
            pump()
        } else if liveDrafts, text.count >= 2 {
            drafts.receive(text)
            pump()
        }
    }

    private func discardDrafts() {
        drafts.discard()
        draftTranslationTask?.cancel()
        draftTimer?.cancel()
        draftTimer = nil
    }

    /// Una traducción por vez: primero las frases terminadas, después la más nueva que se está diciendo.
    private func pump() {
        guard !isTranslating else { return }
        let job: Job
        if !finalQueue.isEmpty {
            job = finalQueue.removeFirst()
        } else {
            guard !presentation.isReadingFinal else { return }
            let now = ContinuousClock.now
            switch drafts.next(at: now) {
            case .idle:
                return
            case .wait(let deadline):
                if draftTimer == nil {
                    draftTimer = Task { [weak self] in
                        try? await ContinuousClock().sleep(until: deadline)
                        guard !Task.isCancelled else { return }
                        self?.draftTimer = nil
                        self?.pump()
                    }
                }
                return
            case .translate(let text):
                sequence += 1
                job = Job(seq: sequence, text: text, isFinal: false,
                          recognizedAt: now, previousOriginal: nil)
            }
        }
        isTranslating = true
        let draftRevision = drafts.revision
        let currentGeneration = generation
        let priorTranslation = history.first.flatMap { $0.original == job.previousOriginal ? $0.spanish : nil }
        let translationTask = Task { [weak self] in
            guard let self else { return }
            var spanish: String?
            var failure: String?
            do {
                try Task.checkCancellation()
                spanish = try await self.translator.translate(job.text, previousOriginal: job.previousOriginal,
                                                               previousSpanish: priorTranslation)
            } catch {
                failure = error.localizedDescription
            }
            guard currentGeneration == self.generation else { return }
            self.isTranslating = false
            self.draftTranslationTask = nil
            if job.isFinal || draftRevision == self.drafts.revision {
                self.show(job, spanish: spanish, failure: failure)
            }
            self.pump()
        }
        if !job.isFinal { draftTranslationTask = translationTask }
    }

    private func show(_ job: Job, spanish: String?, failure: String?) {
        let trimmed = spanish?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let translated: String? = trimmed.isEmpty ? nil : trimmed
        if job.isFinal {
            addToHistory(original: job.text, spanish: translated)
            if dubbingEnabled, phase == .listening, let translated {
                dubbing.enqueueFinal(translated, recognizedAt: job.recognizedAt)
            }
        }
        guard job.seq > lastShownSequence else { return }
        lastShownSequence = job.seq
        guard let translated else {
            guard job.isFinal else { return }
            translationNotice = "Frase sin traducción"
            status = "No se pudo traducir la frase (\(failure ?? "sin respuesta")). El original está en el historial."
            // Conservá cualquier frase terminada durante todo su tiempo de lectura.
            _ = presentation.clearVisibleDraft()
            updatePresentation()
            return
        }
        if translationNotice != nil {
            translationNotice = nil
            status = "Escuchando el episodio."
        }
        let line = SubtitlePresentation.Line(text: translated,
                                             original: translated == job.text ? "" : job.text,
                                             isFinal: job.isFinal)
        presentation.receive(line, at: .now, hold: holdSeconds, paginate: paginator)
        updatePresentation()
    }

    private var paginator: (String) -> [String] {
        let scale = fontScale
        return { SubtitlePiP.pages(for: $0, fontScale: scale) }
    }

    private func updatePresentation() {
        refreshOverlay()
        let deadline = presentation.nextChange
        guard pageDeadline != deadline else { return }
        pageTimer?.cancel()
        pageDeadline = deadline
        guard let deadline else {
            pageTimer = nil
            return
        }
        pageTimer = Task { [weak self] in
            try? await ContinuousClock().sleep(until: deadline)
            guard !Task.isCancelled, let self else { return }
            self.pageTimer = nil
            self.pageDeadline = nil
            self.presentation.advance(at: .now, hold: self.holdSeconds, paginate: self.paginator)
            self.updatePresentation()
            self.pump()
        }
    }

    private func resetSubtitleState() {
        generation += 1
        dubbing.stop()
        previousFinal = nil
        translationNotice = nil
        finalQueue.removeAll()
        discardDrafts()
        draftTranslationTask = nil
        drafts = SubtitleDrafts()
        isTranslating = false
        lastShownSequence = sequence
        pageTimer?.cancel()
        pageTimer = nil
        pageDeadline = nil
        presentation = SubtitlePresentation()
        refreshOverlay()
    }

    // MARK: - Historial

    private func addToHistory(original: String, spanish: String?) {
        history.insert(HistoryItem(original: original, spanish: spanish, date: Date()), at: 0)
        if history.count > 200 {
            history.removeLast(history.count - 200)
        }
    }

    func copyHistory() {
        guard !history.isEmpty else { return }
        let text = history.reversed().map { item in
            if let spanish = item.spanish { return "\(spanish)\n(\(item.original))" }
            return "Sin traducción\nOriginal: \(item.original)"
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
        case .listening: return translationNotice ?? "Escuchando en \(language.name)…"
        case .paused: return "En pausa · tocá ▶ para seguir"
        }
    }

    func refreshOverlay() {
        pip.render(SubtitleFrame(spanish: presentation.text,
                                 original: presentation.original,
                                 status: overlayStatus,
                                 showOriginal: showOriginal,
                                 fontScale: fontScale))
    }
}
