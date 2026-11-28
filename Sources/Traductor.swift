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

    func translate(_ text: String) async throws -> String {
        guard let session else { throw TranslatorError.notConfigured }
        let response = try await session.translate(text)
        return response.targetText
    }
}
