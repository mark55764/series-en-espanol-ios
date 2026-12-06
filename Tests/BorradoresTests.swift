@main
enum BorradoresTests {
    static func main() {
        let start = ContinuousClock.now
        var drafts = SubtitleDrafts()

        drafts.receive("Where")
        let firstRevision = drafts.revision
        precondition(drafts.next(at: start) == .translate("Where"))
        drafts.receive("Where are")
        drafts.receive("Where are you")
        precondition(drafts.next(at: start) == .wait(until: start + .milliseconds(600)))

        // Llega la frase definitiva mientras se traduce el primer borrador.
        drafts.discard()
        precondition(drafts.revision != firstRevision)
        precondition(drafts.next(at: start + .seconds(1)) == .idle)

        // Mientras se traduce la frase definitiva, llega el turno siguiente.
        drafts.receive("I am")
        let finalShown = start + .seconds(2)
        drafts.displayedFinal(at: finalShown)
        let release = finalShown + .milliseconds(1200)
        precondition(drafts.next(at: finalShown) == .wait(until: release))
        drafts.receive("I am here")
        precondition(drafts.next(at: release - .milliseconds(1)) == .wait(until: release))
        precondition(drafts.next(at: release) == .translate("I am here"))
        drafts.receive("I am here")
        precondition(drafts.next(at: release) == .idle)

        // Desactivar los borradores descarta lo pendiente y la respuesta en vuelo.
        let inFlight = drafts.revision
        drafts.receive("I am here now")
        drafts.discard()
        precondition(drafts.revision != inFlight)
        precondition(drafts.next(at: release + .seconds(1)) == .idle)
        drafts.receive("I am here")
        precondition(drafts.next(at: release + .seconds(1)) == .translate("I am here"))
    }
}
