import Foundation
import Speech
import Translation

/// Idioma que se habla en el episodio.
enum EpisodeLanguage: String, CaseIterable, Identifiable {
    case chino
    case ingles

    var id: String { rawValue }

    var title: String { self == .chino ? "Chino" : "Inglés" }

    /// "chino" / "inglés", para armar frases.
    var name: String { self == .chino ? "chino" : "inglés" }

    /// Identificadores de voz que se prueban en orden.
    var speechIdentifiers: [String] {
        switch self {
        case .chino: return ["zh-CN", "zh-Hans-CN", "zh-Hans", "zh"]
        case .ingles: return ["en-US", "en-GB", "en"]
        }
    }

    var languageCode: String { self == .chino ? "zh" : "en" }
    var preferredRegion: String { self == .chino ? "CN" : "US" }

    /// Frase de prueba que el iPhone dice en voz alta.
    var samplePhrase: String {
        switch self {
        case .chino: return "你终于回来了。我一直在等你，我们回家吧。"
        case .ingles: return "You finally came back. I have been waiting for you all night. Let's go home."
        }
    }

    var sampleVoice: String { self == .chino ? "zh-CN" : "en-US" }
}

enum LanguageResolver {
    /// Busca el idioma de reconocimiento de voz que tiene el iPhone para el episodio.
    static func speechLocale(for language: EpisodeLanguage) async -> Locale? {
        let supported = await SpeechTranscriber.supportedLocales
        for identifier in language.speechIdentifiers {
            let wanted = Locale(identifier: identifier).identifier(.bcp47)
            if let match = supported.first(where: { $0.identifier(.bcp47) == wanted }) {
                return match
            }
        }
        let sameLanguage = supported.filter { $0.language.languageCode?.identifier == language.languageCode }
        if let regional = sameLanguage.first(where: { $0.region?.identifier == language.preferredRegion }) {
            return regional
        }
        return sameLanguage.first
    }

    static func isSpeechInstalled(_ locale: Locale) async -> Bool {
        let installed = await SpeechTranscriber.installedLocales
        let wanted = locale.identifier(.bcp47)
        return installed.contains { $0.identifier(.bcp47) == wanted }
    }

    /// Idioma de origen para el traductor de Apple.
    static func translationSource(for language: EpisodeLanguage) async -> Locale.Language {
        let supported = await LanguageAvailability().supportedLanguages
        let sameLanguage = supported.filter { $0.languageCode?.identifier == language.languageCode }
        if language == .chino {
            if let simplified = sameLanguage.first(where: { $0.script?.identifier == "Hans" || $0.region?.identifier == "CN" }) {
                return simplified
            }
            return sameLanguage.first ?? Locale.Language(identifier: "zh-Hans")
        }
        if let us = sameLanguage.first(where: { $0.region?.identifier == "US" }) {
            return us
        }
        return sameLanguage.first ?? Locale.Language(identifier: "en")
    }

    /// Español para el traductor de Apple.
    static func spanish() async -> Locale.Language {
        let supported = await LanguageAvailability().supportedLanguages
        let spanish = supported.filter { $0.languageCode?.identifier == "es" }
        return spanish.first ?? Locale.Language(identifier: "es")
    }
}
