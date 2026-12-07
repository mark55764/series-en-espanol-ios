import Translation
import XCTest
@testable import SeriesEnEspanol

final class ReintentoHistorialTests: XCTestCase {
    @MainActor
    func testSesionRealDelHistorialSeConfiguraAntesDeTraducir() async throws {
        let source = await LanguageResolver.translationSource(for: .ingles)
        let target = await LanguageResolver.spanish()
        let availability = await LanguageAvailability().status(from: source, to: target)
        let model = AppModel()
        model.addToHistory(original: "The door code is 4827.", spanish: nil, language: .ingles)
        let id = try XCTUnwrap(model.history.first?.id)
        await model.retryHistory(id)
        let item = try XCTUnwrap(model.history.first)
        if let spanish = item.spanish {
            XCTAssertEqual(spanish.filter(\.isNumber), "4827")
        } else if case .failed(let message) = item.retryState {
            // El simulador puede carecer de idiomas. Debe llegar hasta el motor de Apple.
            XCTAssertFalse(message.contains(LiveTranslator.TranslatorError.notConfigured.localizedDescription), message)
            if case .installed = availability { XCTFail(message) }
        } else {
            XCTFail("El reintento no terminó.")
        }
    }

    @MainActor
    func testReintentoConservaIdiomaIdentidadYOrden() async throws {
        var calls = 0
        var duringTranslation: @MainActor () async -> Void = {}
        let model = AppModel { original, language in
            calls += 1
            XCTAssertEqual(original, "他没来。")
            XCTAssertEqual(language, .chino)
            if calls == 1 { await duringTranslation() }
            return "  No vino.\n"
        }
        model.addToHistory(original: "他没来。", spanish: nil, language: .chino)
        let first = try XCTUnwrap(model.history.first)
        duringTranslation = { [weak model] in
            guard let model else { return }
            XCTAssertEqual(model.history.first?.retryState, .translating)
            model.addToHistory(original: "She's here.", spanish: "Está aquí.", language: .ingles)
            await model.retryHistory(first.id)
        }
        await model.retryHistory(first.id)

        XCTAssertEqual(calls, 1)
        XCTAssertEqual(model.history.map(\.spanish), ["Está aquí.", "No vino."])
        XCTAssertEqual(model.history.last?.id, first.id)
        XCTAssertEqual(model.history.last?.date, first.date)
    }

    @MainActor
    func testBorrarDuranteElReintentoDescartaLaRespuesta() async throws {
        var clear: () -> Void = {}
        let model = AppModel { _, _ in
            clear()
            return "No vino."
        }
        model.addToHistory(original: "他没来。", spanish: nil, language: .chino)
        let item = try XCTUnwrap(model.history.first)
        clear = { [weak model] in model?.clearHistory() }
        await model.retryHistory(item.id)
        XCTAssertTrue(model.history.isEmpty)
    }

    @MainActor
    func testRecuperaSoloLasPendientesDelIdiomaPreparado() async throws {
        var attempts: [String] = []
        let model = AppModel { text, language in
            XCTAssertEqual(language, .chino)
            attempts.append(text)
            return attempts.count == 1 ? "" : "Traducción"
        }
        model.addToHistory(original: "早上好", spanish: nil, language: .chino)
        model.addToHistory(original: "Good morning", spanish: nil, language: .ingles)
        model.addToHistory(original: "你好", spanish: "Hola", language: .chino)
        model.addToHistory(original: "谢谢", spanish: nil, language: .chino)
        await model.recoverHistory(for: .chino)
        XCTAssertEqual(attempts, ["早上好", "谢谢"])
        XCTAssertEqual(model.history.map(\.spanish), ["Traducción", "Hola", nil, nil])
        let failed = try XCTUnwrap(model.history.last)
        guard case .failed = failed.retryState else { return XCTFail("Falta el error de la frase.") }
        await model.retryHistory(failed.id)
        XCTAssertEqual(model.history.last?.spanish, "Traducción")
        XCTAssertEqual(model.history.last?.retryState, .idle)
    }
}
