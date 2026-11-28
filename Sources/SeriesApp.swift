import SwiftUI

@main
struct SeriesApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            PantallaPrincipal()
                .environmentObject(model)
                .preferredColorScheme(.dark)
                .tint(Tema.coral)
        }
    }
}
