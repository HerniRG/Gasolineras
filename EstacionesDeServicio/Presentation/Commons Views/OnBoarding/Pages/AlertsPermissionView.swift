import SwiftUI

struct AlertsPermissionView: View {
    @EnvironmentObject var viewModel: GasolinerasViewModel
    var onFinish: () -> Void

    @State private var enabled = PriceAlerts.isEnabled
    @State private var denied = false

    var body: some View {
        VStack(spacing: 16) {
            ScrollView {
                VStack(spacing: 24) {
                    Image(systemName: "bell.badge.fill")
                        .font(.system(size: 64))
                        .foregroundStyle(Color.accentColor)
                        .padding(.top, 40)
                        .accessibilityHidden(true)
                    Text("Que no se te escape una bajada")
                        .font(.largeTitle.bold())
                        .multilineTextAlignment(.center)
                    FeatureRow(icon: "heart.fill", color: .pink, title: "Guarda tus favoritas",
                               text: "Desliza una gasolinera en la lista o pulsa el corazón en su ficha.")
                    FeatureRow(icon: "bell.fill", color: .orange, title: "Te avisamos si bajan",
                               text: "iOS decide cuándo comprobar los precios, así que el aviso puede tardar horas.")
                    FeatureRow(icon: "square.grid.2x2.fill", color: .purple, title: "Widget y Siri",
                               text: "Añade el widget a tu pantalla o pregunta: «Gasolinera más barata en Tu Gasolinera».")
                    if denied {
                        Text("Las notificaciones están desactivadas. Puedes permitirlas en Ajustes.")
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .multilineTextAlignment(.center)
                    }
                }
                .padding(.horizontal)
            }

            OnboardingButton(title: enabled ? "Finalizar" : "Activar avisos") {
                if enabled {
                    onFinish()
                } else if denied {
                    viewModel.openSettings()
                } else {
                    Task {
                        enabled = await PriceAlerts.enable()
                        denied = !enabled
                        if enabled { onFinish() }
                    }
                }
            }
            Button("Ahora no", action: onFinish)
                .foregroundStyle(.secondary)
                .opacity(enabled ? 0 : 1)
                .disabled(enabled)
        }
        .padding()
        .padding(.bottom, 44)
    }
}

#Preview {
    AlertsPermissionView { }
        .environmentObject(GasolinerasViewModel())
}
