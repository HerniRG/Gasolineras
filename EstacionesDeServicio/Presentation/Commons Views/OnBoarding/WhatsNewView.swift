import SwiftUI

/// Novedades para quien ya tenía la app instalada
struct WhatsNewView: View {
    static let version = "1.4"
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
                    FeatureRow(icon: "fuelpump.fill", color: .teal, title: "El viaje entero de un toque",
                               text: "Usa todas las paradas recomendadas a la vez, o cambia una y la app completa las que falten.")
                    FeatureRow(icon: "arrow.up.circle.fill", color: .orange, title: "Sin salirte de la ruta",
                               text: "Las paradas que te propone se comprueban por carretera: nada de dar la vuelta ni salir de la autovía.")
                    FeatureRow(icon: "bookmark.fill", color: .purple, title: "Tu viaje te espera",
                               text: "Si la app se cierra, la ruta y tus paradas siguen ahí durante un día.")
                    FeatureRow(icon: "arrow.triangle.turn.up.right.diamond.fill", color: .indigo, title: "Navega sin quedarte corto",
                               text: "Si vas a una gasolinera a la que no llegas, antes te lleva a repostar.")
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
