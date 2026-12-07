import SwiftUI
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
                    Text("Agrega una línea en \(model.language.name) sobre el español.")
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
        Tarjeta {
            DisclosureGroup(isExpanded: $historialAbierto) {
                if model.history.isEmpty {
                    Text("Las frases terminadas aparecen acá.")
                        .font(.subheadline)
                        .foregroundStyle(Tema.textoSuave)
                } else {
                    HStack(spacing: 20) {
                        Button("Copiar") { model.copyHistory() }
                        Button("Borrar", role: .destructive) { model.clearHistory() }
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    LazyVStack(alignment: .leading, spacing: 14) {
                        ForEach(model.history) { item in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.spanish ?? "Sin traducción")
                                    .foregroundStyle(.white)
                                if model.showOriginal || item.spanish == nil {
                                    Text(item.spanish == nil ? "Original: \(item.original)" : item.original)
                                        .font(.footnote)
                                        .foregroundStyle(Tema.textoSuave)
                                }
                                if item.spanish == nil {
                                    if case .failed(let message) = item.retryState {
                                        Text(message)
                                            .font(.footnote)
                                            .foregroundStyle(Tema.textoSuave)
                                    }
                                    Button(item.retryState == .translating ? "Traduciendo…" : "Reintentar") {
                                        Task { await model.retryHistory(item.id) }
                                    }
                                    .disabled(item.retryState == .translating)
                                }
                            }
                            .textSelection(.enabled)
                        }
                    }
                }
            } label: {
                TituloSeccion(texto: "Historial")
            }
            .tint(Tema.coral)
        }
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
