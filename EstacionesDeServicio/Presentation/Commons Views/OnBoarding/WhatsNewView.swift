import SwiftUI

/// Novedades para quien ya tenía la app instalada
struct WhatsNewView: View {
    static let version = "1.2"
    static let seenKey = "whatsNewSeen"

    @Environment(\.dismiss) private var dismiss
    @State private var alertsEnabled = PriceAlerts.isEnabled

    var body: some View {
        VStack(spacing: 12) {
            ScrollView {
                VStack(spacing: 12) {
                    Text("Novedades en Tu Gasolinera")
                        .font(.title.bold())
                        .multilineTextAlignment(.center)
                        .padding(.top, 20)
                        .padding(.bottom, 6)
                    FeatureRow(icon: "bolt.fill", color: .yellow, title: "Más rápida y con mapa nuevo",
                               text: "Precios al instante y gasolineras agrupadas en el mapa.")
                    FeatureRow(icon: "point.topleft.down.to.point.bottomright.curvepath", color: .teal, title: "Gasolineras en tu ruta",
                               text: "Elige destino y compara las paradas contando el desvío.")
                    FeatureRow(icon: "mappin.and.ellipse", color: .red, title: "Busca cualquier lugar",
                               text: "Mira los precios de otra ciudad antes de ir.")
                    FeatureRow(icon: "chart.xyaxis.line", color: .indigo, title: "Histórico de precios",
                               text: "En cada ficha, la evolución de los últimos 30 días.")
                    FeatureRow(icon: "bell.fill", color: .orange, title: "Favoritas y avisos",
                               text: "Recibe un aviso cuando baje el precio de tus gasolineras.")
                    FeatureRow(icon: "square.grid.2x2.fill", color: .purple, title: "Widget y Siri",
                               text: "El mejor precio en tu pantalla de inicio o preguntando a Siri.")
                    FeatureRow(icon: "fuelpump.fill", color: .accentColor, title: "Más combustibles",
                               text: "Diésel Renovable, AdBlue, 95 Premium y Gasóleo B.")
                }
                .padding(.horizontal)
            }

            if !alertsEnabled {
                Button("Activar avisos de bajada") {
                    Task { alertsEnabled = await PriceAlerts.enable() }
                }
                .font(.headline)
            } else {
                Label("Avisos activados", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(Color.accentColor)
            }
            OnboardingButton(title: "Continuar") { dismiss() }
        }
        .padding()
    }
}

#Preview {
    WhatsNewView()
}
