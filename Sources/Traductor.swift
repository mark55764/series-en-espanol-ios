import Foundation
import Translation

/// Traduce con el traductor de Apple, dentro del iPhone (sin internet una vez descargados los idiomas).
@MainActor
final class LiveTranslator {
    enum TranslatorError: LocalizedError {
        case notConfigured

        var errorDescription: String? { "El traductor todavía no está listo." }
    }

    private var session: TranslationSession?
    private var source: Locale.Language?
    private var target: Locale.Language?

    var isConfigured: Bool { session != nil }

    func configure(source: Locale.Language, target: Locale.Language) {
        if session != nil, self.source == source, self.target == target { return }
        session?.cancel()
        session = TranslationSession(installedSource: source, target: target)
        self.source = source
        self.target = target
    }

    /// Vuelve a crear la sesión (por ejemplo, después de descargar los idiomas).
    func reload() {
        guard let source, let target else { return }
        session?.cancel()
        session = TranslationSession(installedSource: source, target: target)
    }

    func reset() {
        session?.cancel()
        session = nil
        source = nil
        target = nil
    }

    func translate(_ text: String, previousOriginal: String? = nil, previousSpanish: String? = nil,
                   retryTransientFailure: Bool = true) async throws -> String {
        guard let session else { throw TranslatorError.notConfigured }
        if let context = SubtitleTranslationContext(previousOriginal: previousOriginal, previousSpanish: previousSpanish, current: text) {
            let current = try? await translate(context, using: session)
            try Task.checkCancellation()
            guard self.session === session else { throw CancellationError() }
            if let current { return current }
        }

        do {
            let response = try await session.translate(text)
            if !retryTransientFailure || !response.targetText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return response.targetText
            }
        } catch {
            guard retryTransientFailure,
                  (TranslationError.internalError ~= error || TranslationError.alreadyCancelled ~= error) else {
                throw error
            }
        }

        // Una respuesta vacía o un fallo del motor puede resolverse con una sesión nueva.
        try Task.checkCancellation()
        guard self.session === session else { throw CancellationError() }
        reload()
        guard let retrySession = self.session else { throw TranslatorError.notConfigured }
        return try await retrySession.translate(text).targetText
    }

    private func translate(_ context: SubtitleTranslationContext, using session: TranslationSession) async throws -> String? {
        #if compiler(>=6.3)
        if #available(iOS 26.4, *) {
            let response = try await session.translate(context.attributedText)
            if let aligned = response.attributedTargetText, let current = context.currentTranslation(in: aligned) {
                return current
            }
            return context.currentTranslation(in: response.targetText)
        }
        #endif
        let response = try await session.translate(context.plainText)
        return context.currentTranslation(in: response.targetText)
    }
}
