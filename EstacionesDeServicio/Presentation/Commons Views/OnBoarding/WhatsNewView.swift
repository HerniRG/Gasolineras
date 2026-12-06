import SwiftUI

/// Novedades para quien ya tenía la app instalada
struct WhatsNewView: View {
    static let version = "1.3"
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
                    FeatureRow(icon: "location.fill", color: .teal, title: "Sigue tu viaje",
                               text: "La próxima parada y los km que faltan, en la pantalla de bloqueo y la Dynamic Island mientras navegas.")
                    FeatureRow(icon: "clock.fill", color: .orange, title: "Desvío y horario a tu llegada",
                               text: "Cada gasolinera de la ruta indica cuánto te desvía y si estará abierta cuando llegues.")
                    FeatureRow(icon: "square.grid.2x2.fill", color: .purple, title: "Widgets a tu medida",
                               text: "Elige el combustible de cada widget y ponlo también en la pantalla de bloqueo.")
                    FeatureRow(icon: "mic.fill", color: .indigo, title: "Siri te entiende mejor",
                               text: "Pídele la más barata, que te lleve hasta ella o los precios de tus favoritas.")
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
