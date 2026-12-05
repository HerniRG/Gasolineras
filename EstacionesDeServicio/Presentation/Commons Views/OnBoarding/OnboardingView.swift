// OnboardingView.swift
import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject var viewModel: GasolinerasViewModel

    @AppStorage("onboardingCompleted") private var onboardingCompleted = false

    @State private var selectedPage = 0
    @State private var selectedFuelType: FuelType = .gasolina95
    @State private var fuelTankLiters: Double = 50
    @State private var consumption: Double = 6.5

    var body: some View {
        TabView(selection: $selectedPage) {
            // 1) Introducción
            IntroductionView { go(to: 1) }
                .tag(0)

            // 2) Ubicación (opcional)
            GPSActivationView { go(to: 2) }
                .tag(1)

            // 3) Combustible y depósito
            FuelSelectionView(selectedFuelType: $selectedFuelType, fuelTankLiters: $fuelTankLiters,
                              consumption: $consumption) {
                saveFuel()
                go(to: 3)
            }
            .tag(2)

            // 4) Avisos (opcional)
            AlertsPermissionView {
                // También se guarda si se llegó aquí deslizando
                saveFuel()
                // Quien empieza ahora no necesita ver las novedades
                UserDefaults.standard.set(WhatsNewView.version, forKey: WhatsNewView.seenKey)
                onboardingCompleted = true
            }
            .tag(3)
        }
        .tabViewStyle(.page(indexDisplayMode: .always))
        .indexViewStyle(.page(backgroundDisplayMode: .always))
        .onAppear {
            selectedFuelType = viewModel.selectedFuelType
            fuelTankLiters = viewModel.fuelTankLiters
            consumption = viewModel.consumption
            // Los puntos blancos por defecto apenas se ven sobre fondo claro
            UIPageControl.appearance().currentPageIndicatorTintColor = UIColor(named: "AccentColor")
            UIPageControl.appearance().pageIndicatorTintColor = .systemGray3
        }
        // Al conceder el permiso se avanza solo
        .onChange(of: viewModel.locationAuthorized) { _, authorized in
            if authorized && selectedPage == 1 { go(to: 2) }
        }
    }

    private func saveFuel() {
        viewModel.selectedFuelType = selectedFuelType
        viewModel.fuelTankLiters = fuelTankLiters
        viewModel.consumption = consumption
    }

    private func go(to page: Int) {
        withAnimation { selectedPage = page }
    }
}

/// Botón principal común a las pantallas de bienvenida
struct OnboardingButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .tint(.accentColor)
        .padding(.horizontal)
    }
}

#Preview {
    OnboardingView()
        .environmentObject(GasolinerasViewModel())
}
