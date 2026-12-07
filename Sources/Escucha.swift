import AVFoundation
import Speech

/// Convierte el audio del micrófono al formato que pide el reconocedor de voz.
final class BufferConverter {
    enum ConversionError: Error {
        case noConverter
        case noBuffer
        case failed
    }

    private var converter: AVAudioConverter?

    func convert(_ buffer: AVAudioPCMBuffer, to format: AVAudioFormat) throws -> AVAudioPCMBuffer {
        let inputFormat = buffer.format
        if inputFormat == format { return buffer }
        if converter == nil || converter?.inputFormat != inputFormat || converter?.outputFormat != format {
            converter = AVAudioConverter(from: inputFormat, to: format)
            converter?.primeMethod = .none
        }
        guard let converter else { throw ConversionError.noConverter }
        let ratio = converter.outputFormat.sampleRate / converter.inputFormat.sampleRate
        let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 16
        guard let output = AVAudioPCMBuffer(pcmFormat: converter.outputFormat, frameCapacity: capacity) else {
            throw ConversionError.noBuffer
        }
        var error: NSError?
        var consumed = false
        let status = converter.convert(to: output, error: &error) { _, inputStatus in
            if consumed {
                inputStatus.pointee = .noDataNow
                return nil
            }
            consumed = true
            inputStatus.pointee = .haveData
            return buffer
        }
        if status == .error { throw ConversionError.failed }
        return output
    }
}

/// Bandera compartida entre el hilo de audio y la app.
final class AtomicFlag {
    private let lock = NSLock()
    private var value = false

    func set(_ newValue: Bool) {
        lock.lock()
        value = newValue
        lock.unlock()
    }

    func get() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return value
    }
}

/// Contador que solo usa el hilo de audio.
final class TapCounter {
    private let lock = NSLock()
    private var value = 0

    func next() -> Int {
        lock.lock()
        defer { lock.unlock() }
        value &+= 1
        return value
    }
}

/// Escucha el micrófono y reconoce la voz dentro del iPhone, sin grabar ni compartir la pantalla.
@MainActor
final class LiveEngine {
    struct Update {
        let text: String
        let isFinal: Bool
    }

    enum EngineError: LocalizedError {
        case noMicrophone
        case noAudioFormat

        var errorDescription: String? {
            switch self {
            case .noMicrophone: return "No encontré el micrófono del iPhone."
            case .noAudioFormat: return "El reconocimiento de voz de este idioma no está disponible."
            }
        }
    }

    var onUpdate: ((Update) -> Void)?
    var onError: ((String) -> Void)?
    var onLevel: ((Float) -> Void)?

    private let audioEngine = AVAudioEngine()
    private var analyzer: SpeechAnalyzer?
    private var transcriber: SpeechTranscriber?
    private var inputContinuation: AsyncStream<AnalyzerInput>.Continuation?
    private var resultsTask: Task<Void, Never>?
    private var analyzerFormat: AVAudioFormat?
    private let converter = BufferConverter()
    private let pausedFlag = AtomicFlag()
    private let dubbingFlag = AtomicFlag()
    private var speakerTail: Task<Void, Never>?
    private var observers: [NSObjectProtocol] = []
    private(set) var isRunning = false

    var isPaused: Bool {
        get { pausedFlag.get() }
        set { pausedFlag.set(newValue) }
    }

    func setDubbingActive(_ speaking: Bool) {
        speakerTail?.cancel()
        if speaking {
            dubbingFlag.set(true)
        } else {
            // El micrófono puede captar la cola del parlante después de terminar la voz.
            speakerTail = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(150))
                if !Task.isCancelled { self?.dubbingFlag.set(false) }
            }
        }
    }

    /// Descarga, si hace falta, el reconocimiento de voz del idioma.
    static func installSpeechAssets(for locale: Locale, progress: ((Progress) -> Void)? = nil) async throws {
        let module = SpeechTranscriber(locale: locale,
                                       transcriptionOptions: [],
                                       reportingOptions: [.volatileResults],
                                       attributeOptions: [])
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [module]) {
            progress?(request.progress)
            try await request.downloadAndInstall()
        }
    }

    func start(locale: Locale) async throws {
        if isRunning { return }
        isPaused = false

        let transcriber = SpeechTranscriber(locale: locale,
                                            transcriptionOptions: [],
                                            reportingOptions: [.volatileResults],
                                            attributeOptions: [])
        self.transcriber = transcriber
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            try await request.downloadAndInstall()
        }

        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else {
            throw EngineError.noAudioFormat
        }
        analyzerFormat = format

        let analyzer = SpeechAnalyzer(modules: [transcriber])
        self.analyzer = analyzer
        let (stream, continuation) = AsyncStream<AnalyzerInput>.makeStream()
        inputContinuation = continuation

        resultsTask = Task { [weak self] in
            do {
                for try await result in transcriber.results {
                    guard !Task.isCancelled else { return }
                    let text = String(result.text.characters)
                    self?.onUpdate?(Update(text: text, isFinal: result.isFinal))
                }
            } catch is CancellationError {
                // Se detuvo a pedido.
            } catch {
                guard !Task.isCancelled else { return }
                self?.onError?("El reconocimiento de voz se cortó: \(error.localizedDescription)")
            }
        }

        isRunning = true
        do {
            try await analyzer.start(inputSequence: stream)
            try startAudio()
        } catch {
            await stop(finalizeAudio: false)
            throw error
        }
        observeAudioSession()
    }

    func stop(finalizeAudio: Bool = true) async {
        guard isRunning else { return }
        isRunning = false
        speakerTail?.cancel()
        dubbingFlag.set(false)
        removeObservers()
        audioEngine.inputNode.removeTap(onBus: 0)
        audioEngine.stop()
        inputContinuation?.finish()
        inputContinuation = nil
        if finalizeAudio {
            do {
                try await analyzer?.finalizeAndFinishThroughEndOfInput()
                // Finalizar publica el último resultado. Dejá que la tarea termine de leerlo.
                await resultsTask?.value
            } catch {
                resultsTask?.cancel()
            }
        } else {
            // Si start falló antes de aceptar la secuencia, esperar su final bloquearía el cierre.
            resultsTask?.cancel()
            await analyzer?.cancelAndFinishNow()
        }
        resultsTask = nil
        analyzer = nil
        transcriber = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    // MARK: - Audio

    static func configureAudioSession() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord,
                                mode: .default,
                                options: [.mixWithOthers, .defaultToSpeaker, .allowBluetoothA2DP])
        try session.setActive(true)
    }

    private func startAudio() throws {
        try Self.configureAudioSession()
        let input = audioEngine.inputNode
        let inputFormat = input.outputFormat(forBus: 0)
        guard inputFormat.channelCount > 0, inputFormat.sampleRate > 0 else {
            throw EngineError.noMicrophone
        }
        input.removeTap(onBus: 0)
        guard let continuation = inputContinuation, let targetFormat = analyzerFormat else { return }
        let tap = Self.makeTap(continuation: continuation,
                               converter: converter,
                               targetFormat: targetFormat,
                               paused: pausedFlag, dubbing: dubbingFlag) { [weak self] level in
            Task { @MainActor in
                self?.onLevel?(level)
            }
        }
        input.installTap(onBus: 0, bufferSize: 4096, format: inputFormat, block: tap)
        audioEngine.prepare()
        try audioEngine.start()
    }

    /// El bloque corre en el hilo de audio: no toca nada de la interfaz.
    nonisolated private static func makeTap(continuation: AsyncStream<AnalyzerInput>.Continuation,
                                            converter: BufferConverter,
                                            targetFormat: AVAudioFormat,
                                            paused: AtomicFlag,
                                            dubbing: AtomicFlag,
                                            level: @escaping @Sendable (Float) -> Void) -> AVAudioNodeTapBlock {
        let counter = TapCounter()
        return { buffer, _ in
            if counter.next() % 3 == 0 {
                level(Self.rms(buffer))
            }
            if paused.get() { return }
            if let converted = try? converter.convert(buffer, to: targetFormat) {
                if dubbing.get() {
                    // Mantener el reloj del reconocedor y el corte entre frases sin entregarle el doblaje.
                    guard let silence = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: converted.frameLength) else { return }
                    silence.frameLength = converted.frameLength
                    for part in UnsafeMutableAudioBufferListPointer(silence.mutableAudioBufferList) {
                        if let data = part.mData { memset(data, 0, Int(part.mDataByteSize)) }
                    }
                    continuation.yield(AnalyzerInput(buffer: silence))
                } else {
                    continuation.yield(AnalyzerInput(buffer: converted))
                }
            }
        }
    }

    nonisolated private static func rms(_ buffer: AVAudioPCMBuffer) -> Float {
        guard let data = buffer.floatChannelData, buffer.frameLength > 0 else { return 0 }
        let samples = data[0]
        let count = Int(buffer.frameLength)
        var sum: Float = 0
        for index in 0..<count {
            let value = samples[index]
            sum += value * value
        }
        let value = sqrt(sum / Float(count))
        return min(1, value * 6)
    }

    private func restartAudio() {
        guard isRunning else { return }
        audioEngine.inputNode.removeTap(onBus: 0)
        audioEngine.stop()
        do {
            try startAudio()
        } catch {
            onError?("No pude volver a abrir el micrófono: \(error.localizedDescription)")
        }
    }

    private func observeAudioSession() {
        removeObservers()
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification,
                                            object: nil,
                                            queue: .main) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            if type == .ended {
                MainActor.assumeIsolated {
                    self?.restartAudio()
                }
            }
        })
        observers.append(center.addObserver(forName: .AVAudioEngineConfigurationChange,
                                            object: audioEngine,
                                            queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.restartAudio()
            }
        })
        observers.append(center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification,
                                            object: nil,
                                            queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.restartAudio()
            }
        })
    }

    private func removeObservers() {
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
        }
        observers.removeAll()
    }
}
