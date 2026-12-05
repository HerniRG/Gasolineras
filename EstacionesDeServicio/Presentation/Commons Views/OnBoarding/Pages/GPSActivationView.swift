import SwiftUI
import Lottie

struct GPSActivationView: View {
    @EnvironmentObject var viewModel: GasolinerasViewModel
    var onNext: () -> Void // Closure para avanzar a la siguiente página

    var body: some View {
        VStack(spacing: 16) {
            Spacer(minLength: 0)
            LottieView(animation: .named("gps"))
                .looping()
                .frame(maxHeight: 280)
                .accessibilityHidden(true)
            Text("Tu ubicación")
                .font(.largeTitle.bold())
            Text("La usamos para ordenar las gasolineras por cercanía, calcular rutas y mostrar el mejor precio en el widget y en Siri.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            if viewModel.locationDenied {
                Text("Permiso denegado. Puedes activarlo en Ajustes.")
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
            }
            Spacer(minLength: 0)
            OnboardingButton(title: title) {
                if viewModel.locationAuthorized {
                    onNext()
                } else if viewModel.locationDenied {
                    viewModel.openSettings()
                } else {
                    viewModel.requestLocationPermission()
                }
            }
            Button("Ahora no", action: onNext)
                .foregroundStyle(.secondary)
                .opacity(viewModel.locationAuthorized ? 0 : 1)
                .disabled(viewModel.locationAuthorized)
        }
        .padding()
        .padding(.bottom, 44)
    }

    private var title: String {
        if viewModel.locationAuthorized { return "Continuar" }
        return viewModel.locationDenied ? "Abrir Ajustes" : "Activar ubicación"
    }
}

#Preview {
    GPSActivationView { }
        .environmentObject(GasolinerasViewModel())
}
