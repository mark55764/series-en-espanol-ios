import SwiftUI

enum Tema {
    static let coral = Color(red: 0.97, green: 0.52, blue: 0.43)
    static let fondo = Color.black
    static let tarjeta = Color(white: 0.11)
    static let tarjetaClara = Color(white: 0.17)
    static let elegido = Color(red: 0.19, green: 0.11, blue: 0.10)
    static let textoSuave = Color(white: 0.62)
}

/// Tarjeta gris redondeada, como en la app vieja.
struct Tarjeta<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            content
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Tema.tarjeta))
    }
}

struct TituloSeccion: View {
    let texto: String

    var body: some View {
        Text(texto)
            .font(.title3.weight(.semibold))
            .foregroundStyle(.white)
    }
}

struct BotonPrincipal: ButtonStyle {
    var color: Color = Tema.coral
    var textoOscuro = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.title3.weight(.bold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .foregroundStyle(textoOscuro ? Color.black : Color.white)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(color))
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

struct BotonSecundario: ButtonStyle {
    var activo = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 58)
            .padding(.horizontal, 4)
            .foregroundStyle(activo ? Tema.coral : .white)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(activo ? Tema.elegido : Tema.tarjetaClara))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// Ícono coral con líneas de subtítulos.
struct IconoApp: View {
    var tamano: CGFloat = 64

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: tamano * 0.26, style: .continuous)
                .fill(Tema.coral)
            VStack(alignment: .leading, spacing: tamano * 0.1) {
                HStack(spacing: tamano * 0.07) {
                    Capsule().frame(width: tamano * 0.16, height: tamano * 0.09)
                    Capsule().frame(width: tamano * 0.34, height: tamano * 0.09)
                }
                HStack(spacing: tamano * 0.07) {
                    Capsule().frame(width: tamano * 0.34, height: tamano * 0.09)
                    Capsule().frame(width: tamano * 0.16, height: tamano * 0.09)
                }
            }
            .foregroundStyle(Color.black.opacity(0.78))
        }
        .frame(width: tamano, height: tamano * 0.82)
    }
}

/// Barrita que muestra si el micrófono está oyendo algo.
struct MedidorNivel: View {
    let nivel: Float
    let activo: Bool

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Tema.tarjetaClara)
                Capsule()
                    .fill(activo ? Tema.coral : Tema.textoSuave)
                    .frame(width: max(6, geo.size.width * CGFloat(activo ? nivel : 0)))
                    .animation(.easeOut(duration: 0.15), value: nivel)
            }
        }
        .frame(height: 6)
    }
}
