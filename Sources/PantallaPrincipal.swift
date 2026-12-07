import CoreText
import SwiftUI
import UIKit
import Translation

struct PantallaPrincipal: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var historialAbierto = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                encabezado
                selectorIdioma
                TarjetaDramaBox(pip: model.pip)
                filaPreparar
                ajustes
                historial
                comoSeUsa
                pie
            }
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .padding(.bottom, 40)
        }
        .background(Tema.fondo.ignoresSafeArea())
        .scrollIndicators(.hidden)
        .sheet(isPresented: $historialAbierto) {
            LectorHistorial()
        }
        .translationTask(model.translationConfig) { session in
            await model.runTranslationPreparation(session)
        }
        .onChange(of: scenePhase) { _, nuevo in
            if nuevo == .active {
                Task { await model.refreshPreparation() }
            }
        }
    }

    // MARK: - Partes

    private var encabezado: some View {
        VStack(alignment: .leading, spacing: 12) {
            IconoApp(tamano: 60)
            Text("Series en español")
                .font(.system(size: 38, weight: .bold))
                .foregroundStyle(.white)
            Text("Subtítulos y doblaje en español para tus episodios de DramaBox.")
                .font(.title3)
                .foregroundStyle(Tema.textoSuave)
        }
    }

    private var selectorIdioma: some View {
        VStack(alignment: .leading, spacing: 12) {
            TituloSeccion(texto: "Idioma del episodio")
            HStack(spacing: 10) {
                ForEach(EpisodeLanguage.allCases) { idioma in
                    let elegido = model.language == idioma
                    Button {
                        model.language = idioma
                    } label: {
                        HStack(spacing: 8) {
                            if elegido { Image(systemName: "checkmark").font(.headline.weight(.bold)) }
                            Text(idioma.title)
                        }
                        .font(.title3.weight(elegido ? .semibold : .regular))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .foregroundStyle(.white)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(elegido ? Tema.elegido : Tema.tarjeta))
                    }
                    .buttonStyle(.plain)
                    .disabled(model.phase == .starting || model.phase == .stopping)
                }
            }
        }
    }

    private var filaPreparar: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                model.prepare()
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: iconoPreparar)
                    Text("Preparar \(model.language.name) y español")
                }
                .font(.title3)
                .foregroundStyle(Tema.coral)
            }
            .buttonStyle(.plain)
            .disabled(model.isPreparing)

            if let progreso = model.downloadProgress {
                ProgressView(value: progreso)
                    .tint(Tema.coral)
            } else if model.isPreparing {
                ProgressView()
                    .tint(Tema.coral)
            }

            Text(textoPreparar)
                .font(.subheadline)
                .foregroundStyle(Tema.textoSuave)
        }
    }

    private var iconoPreparar: String {
        switch model.preparation {
        case .ready: return "checkmark.circle"
        case .unsupported, .failed: return "exclamationmark.circle"
        default: return "arrow.down.circle"
        }
    }

    private var textoPreparar: String {
        switch model.preparation {
        case .checking: return "Revisando los idiomas del iPhone…"
        case .ready: return "Listo: la voz en \(model.language.name) y la traducción al español ya están en el iPhone."
        case .needed(let texto), .working(let texto), .unsupported(let texto), .failed(let texto): return texto
        }
    }

    private var ajustes: some View {
        Tarjeta {
            TituloSeccion(texto: "Ajustes")
            VStack(alignment: .leading, spacing: 6) {
                Text("Tamaño de la letra: \(Int((model.fontScale * 100).rounded())) %")
                    .foregroundStyle(.white)
                Slider(value: $model.fontScale, in: 0.8...1.4, step: 0.1)
                    .tint(Tema.coral)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Ocultar el último subtítulo después de \(Int(model.holdSeconds)) s")
                    .foregroundStyle(.white)
                Slider(value: $model.holdSeconds, in: 2...10, step: 1)
                    .tint(Tema.coral)
            }
            Toggle(isOn: $model.showOriginal) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Mostrar también el original").foregroundStyle(.white)
                    Text("Muestra ambos idiomas cuando cada uno tiene una sola oración. El original completo está en Historial.")
                        .font(.footnote).foregroundStyle(Tema.textoSuave)
                }
            }
            .tint(Tema.coral)
            Toggle(isOn: $model.liveDrafts) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Traducir mientras hablan").foregroundStyle(.white)
                    Text("Muestra borradores que pueden cambiar mientras se escucha la frase.")
                        .font(.footnote).foregroundStyle(Tema.textoSuave)
                }
            }
            .tint(Tema.coral)
        }
    }

    private var historial: some View {
        Button {
            historialAbierto = true
        } label: {
            Tarjeta {
                HStack {
                    TituloSeccion(texto: "Historial")
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(Tema.textoSuave)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var comoSeUsa: some View {
        Tarjeta {
            TituloSeccion(texto: "Cómo se usa")
            VStack(alignment: .leading, spacing: 10) {
                paso(1, "La primera vez, con Wi-Fi, tocá «Preparar \(model.language.name) y español» y aceptá la descarga.")
                paso(2, "Elegí el idioma del episodio. Si querés escuchar la traducción, activá Doblaje en español. Tocá Empezar.")
                paso(3, "Abrí DramaBox y poné el episodio con el parlante del iPhone, sin auriculares.")
                paso(4, "La ventanita queda encima de DramaBox. Podés moverla, agrandarla con dos dedos o esconderla al costado.")
                paso(5, "Con ⏸ en la ventanita pausás la escucha y el doblaje. Con ▶ siguen.")
                paso(6, "Cada 7 días abrí SideStore y tocá Refresh All (con Wi-Fi y LocalDevVPN) para que la app no venza.")
            }
        }
    }

    private func paso(_ numero: Int, _ texto: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(numero)")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.black)
                .frame(width: 24, height: 24)
                .background(Circle().fill(Tema.coral))
            Text(texto)
                .font(.subheadline)
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var pie: some View {
        Text("Todo pasa dentro del iPhone: escucha por el micrófono, no graba ni comparte la pantalla y el audio no sale del teléfono.")
            .font(.footnote)
            .foregroundStyle(Tema.textoSuave)
    }
}

/// Guarda la frase seleccionada aunque lleguen otras mientras se lee.
private struct LectorHistorial: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var cerrar
    @State private var seleccion: HistoryItem?
    @State private var paginas: [String] = []
    @State private var pagina = 0
    @State private var verOriginal = false
    @State private var anchoTexto: CGFloat = 0
    @ScaledMetric(relativeTo: .title2) private var tamano: CGFloat = 22

    private var fuente: UIFont {
        UIFont.systemFont(ofSize: tamano * CGFloat(model.fontScale), weight: .semibold)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let entrada = seleccion {
                    lector(entrada)
                } else {
                    Text("Las frases terminadas aparecen acá.")
                        .foregroundStyle(Tema.textoSuave)
                }
            }
            .padding()
            .frame(maxWidth: .infinity)
            .navigationTitle("Historial")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cerrar") { cerrar() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button("Copiar historial") { model.copyHistory() }
                        Button("Borrar historial", role: .destructive) {
                            model.clearHistory()
                            seleccionar(nil)
                        }
                    } label: {
                        Label("Acciones del historial", systemImage: "ellipsis.circle")
                    }
                    .disabled(model.history.isEmpty)
                }
            }
        }
        .tint(Tema.coral)
        .onChange(of: fuente.pointSize) { _, _ in reajustarPaginas() }
        .onChange(of: model.history, initial: true) { _, historial in
            guard let ultima = historial.first else {
                seleccionar(nil)
                return
            }
            guard let anterior = seleccion else {
                seleccionar(ultima)
                return
            }
            if let actual = historial.first(where: { $0.id == anterior.id }), actual != anterior {
                if actual.spanish != anterior.spanish && !verOriginal {
                    seleccionar(actual)
                } else {
                    seleccion = actual
                }
            }
        }
    }

    private func lector(_ entrada: HistoryItem) -> some View {
        let historial = model.history
        let indice = historial.firstIndex { $0.id == entrada.id } ?? historial.count
        let anterior = indice + 1 < historial.count ? historial[indice + 1] : nil
        let siguiente = indice > 0 ? historial[indice - 1] : nil
        return VStack(alignment: .leading, spacing: 20) {
            if entrada.spanish != nil {
                Picker("Idioma de lectura", selection: $verOriginal) {
                    Text("Español").tag(false)
                    Text("Original · " + entrada.language.title).tag(true)
                }
                .pickerStyle(.segmented)
                .onChange(of: verOriginal) { _, _ in seleccionar(entrada) }
            } else {
                Text("Sin traducción · Original en " + entrada.language.name)
                    .font(.subheadline)
            }

            Tarjeta {
                Text(paginas.indices.contains(pagina) ? paginas[pagina] : "")
                    .font(Font(fuente as CTFont))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .textSelection(.enabled)
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { ancho in
                        anchoTexto = ancho
                        reajustarPaginas()
                    }
            }
            if paginas.count > 1 {
                Text("Parte \(pagina + 1) de \(paginas.count)")
                    .font(.footnote)
                    .foregroundStyle(Tema.textoSuave)
            }

            if entrada.spanish == nil && indice < historial.count {
                if case .failed(let mensaje) = entrada.retryState {
                    Text(mensaje).font(.footnote)
                }
                Button(entrada.retryState == .translating ? "Traduciendo…" : "Reintentar") {
                    Task { await model.retryHistory(entrada.id) }
                }
                .disabled(entrada.retryState == .translating)
            }

            HStack {
                Button("Anterior") {
                    if pagina > 0 { pagina -= 1 }
                    else if let anterior { seleccionar(anterior, desdeElFinal: true) }
                }
                .disabled(pagina == 0 && anterior == nil)
                Spacer()
                Button("Siguiente") {
                    if pagina + 1 < paginas.count { pagina += 1 }
                    else if let siguiente { seleccionar(siguiente) }
                }
                .disabled(pagina + 1 >= paginas.count && siguiente == nil)
            }
            .buttonStyle(.bordered)
        }
    }

    private func seleccionar(_ entrada: HistoryItem?, desdeElFinal: Bool = false) {
        seleccion = entrada
        let texto = entrada.map { verOriginal ? $0.original : ($0.spanish ?? $0.original) } ?? ""
        paginas = SubtitlePagination.pages(for: texto, font: fuente as CTFont, width: anchoTexto)
        pagina = desdeElFinal ? max(0, paginas.count - 1) : 0
    }

    private func reajustarPaginas() {
        let leidos = paginas.prefix(pagina).joined().filter { !$0.isWhitespace }.count
        seleccionar(seleccion)
        var fin = 0
        for (indice, parte) in paginas.enumerated() {
            fin += parte.filter { !$0.isWhitespace }.count
            if fin > leidos {
                pagina = indice
                break
            }
        }
    }
}

/// Tarjeta principal: vista previa, Empezar/Detener y botones.
struct TarjetaDramaBox: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject var pip: SubtitlePiP

    var body: some View {
        Tarjeta {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: "mic.fill")
                    .font(.title2)
                    .foregroundStyle(Tema.coral)
                    .frame(width: 30)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Usar con la app DramaBox")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.white)
                    Text("Subtítulos por micrófono, sin grabar ni compartir la pantalla.")
                        .font(.subheadline)
                        .foregroundStyle(Tema.textoSuave)
                }
            }

            SubtitleLayerView(pip: pip)
                .aspectRatio(SubtitlePiP.renderSize.width / SubtitlePiP.renderSize.height, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color.white.opacity(0.08), lineWidth: 1))

            VStack(alignment: .leading, spacing: 8) {
                Text(model.status)
                    .font(.subheadline)
                    .foregroundStyle(Tema.textoSuave)
                    .fixedSize(horizontal: false, vertical: true)
                MedidorNivel(nivel: model.level, activo: model.phase == .listening)
            }

            Toggle(isOn: $model.dubbingEnabled) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Doblaje en español").foregroundStyle(.white)
                    Text("Escuchá cada frase después de la traducción. Si hablan encima de la voz española, podés perder parte del diálogo.")
                        .font(.footnote).foregroundStyle(Tema.textoSuave)
                }
            }
            .tint(Tema.coral)

            if model.phase != .idle {
                Button {
                    model.stop()
                } label: {
                    Label(model.phase == .stopping ? "Terminando…" : "Detener", systemImage: "stop.fill")
                }
                .buttonStyle(BotonPrincipal(color: Tema.tarjetaClara, textoOscuro: false))
                .disabled(model.phase == .starting || model.phase == .stopping)
            } else {
                Button {
                    model.start()
                } label: {
                    Label("Empezar", systemImage: "play.fill")
                }
                .buttonStyle(BotonPrincipal())
            }

            HStack(spacing: 10) {
                Button {
                    model.togglePause()
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: model.phase == .paused ? "play.fill" : "pause.fill")
                        Text(model.phase == .paused ? "Seguir" : "Pausar")
                    }
                }
                .buttonStyle(BotonSecundario(activo: model.phase == .paused))
                .disabled(!model.isRunning)

                Button {
                    model.toggleFloatingWindow()
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: pip.isActive ? "pip.exit" : "pip.enter")
                        Text(pip.isActive ? "Cerrar ventanita" : "Ventanita flotante")
                    }
                }
                .buttonStyle(BotonSecundario(activo: pip.isActive))

                Button {
                    model.playSample()
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "speaker.wave.2.fill")
                        Text("Probar")
                    }
                }
                .buttonStyle(BotonSecundario())
                .disabled(model.phase == .starting || model.phase == .stopping)
            }

            Label("Poné DramaBox con el parlante del iPhone (sin auriculares) y el volumen a más de la mitad.",
                  systemImage: "speaker.wave.3")
                .font(.footnote)
                .foregroundStyle(Tema.textoSuave)
        }
    }
}
