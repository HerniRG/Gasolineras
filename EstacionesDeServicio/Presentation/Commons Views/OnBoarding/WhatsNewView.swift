import SwiftUI

/// Novedades para quien ya tenía la app instalada
struct WhatsNewView: View {
    static let version = "1.5"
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
                    FeatureRow(icon: "tag.fill", color: .teal, title: "Reconoce tu marca",
                               text: "Repsol, Shell, BP, Moeve, Galp y muchas más con su logo en el mapa, la lista, la ficha y la ruta.")
                    FeatureRow(icon: "leaf.fill", color: .green, title: "Diésel Renovable en la lista",
                               text: "Si una gasolinera no tiene Gasóleo Premium pero sí Diésel Renovable, ves su precio debajo.")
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
