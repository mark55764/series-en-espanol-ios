import NaturalLanguage
import Translation
import XCTest
@testable import SeriesEnEspanol

final class TraduccionDelDialogoTests: XCTestCase {
    @MainActor
    func testCambioDeCodigoEnMandarin() async throws {
        let source = await LanguageResolver.translationSource(for: .chino)
        let target = await LanguageResolver.spanish()
        guard case .installed = await LanguageAvailability().status(from: source, to: target) else {
            throw XCTSkip("La prueba de traducción real requiere los idiomas instalados en el dispositivo.")
        }

        let translator = LiveTranslator()
        translator.configure(source: source, target: target)
        let first = "请记住，昨天的开门密码是4827。"
        let second = "今天换了新的开门密码，请输入9316才能打开这扇门。"
        let firstSpanish = try await translator.translate(first)
        let secondSpanish = try await translator.translate(second, previousOriginal: first, previousSpanish: firstSpanish)

        XCTAssertEqual(firstSpanish.filter(\.isNumber), "4827", firstSpanish)
        XCTAssertEqual(secondSpanish.filter(\.isNumber), "9316", secondSpanish)
        XCTAssertEqual(NLLanguageRecognizer.dominantLanguage(for: secondSpanish), .spanish, secondSpanish)
    }
}
