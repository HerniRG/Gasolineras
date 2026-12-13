import SwiftUI

struct RootView: View {
    @AppStorage("onboardingCompleted") private var onboardingCompleted = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject var viewModel: GasolinerasViewModel
    @AppStorage(WhatsNewView.seenKey) private var whatsNewSeen = ""
    @State private var showsWhatsNew = false
    @State private var showsSearch = false
    
    var body: some View {
        ZStack {
            if onboardingCompleted {
                GasolinerasView(isNavigatingToSearch: $showsSearch)
                    .transition(.opacity)
            } else {
                OnboardingView { showsSearch = true }
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: onboardingCompleted)
        .onAppear {
            showsWhatsNew = onboardingCompleted && whatsNewSeen != WhatsNewView.version
        }
        .sheet(isPresented: $showsWhatsNew, onDismiss: { whatsNewSeen = WhatsNewView.version }) {
            WhatsNewView()
        }
    }
}


//preview
#Preview {
    
    RootView()
        .environmentObject(GasolinerasViewModel())
}
