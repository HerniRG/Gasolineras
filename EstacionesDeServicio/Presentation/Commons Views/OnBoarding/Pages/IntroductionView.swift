import SwiftUI
import Lottie

struct IntroductionView: View {
    var onNext: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Spacer(minLength: 0)
            LottieView(animation: .named("welcome"))
                .looping()
                .frame(maxHeight: 280)
                .accessibilityHidden(true)
            Text("Bienvenido a Tu Gasolinera")
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
            Text("Encuentra el mejor precio cerca de ti o en tu ruta, consulta su evolución y ahorra en cada repostaje.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Spacer(minLength: 0)
            OnboardingButton(title: "Empezar", action: onNext)
        }
        .padding()
        .padding(.bottom, 44)
    }
}

#Preview {
    IntroductionView { }
}
