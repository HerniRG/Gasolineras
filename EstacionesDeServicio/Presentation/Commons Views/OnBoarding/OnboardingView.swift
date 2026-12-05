// OnboardingView.swift
import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject var viewModel: GasolinerasViewModel

    @AppStorage("onboardingCompleted") private var onboardingCompleted = false

    @State private var selectedPage = 0
    @State private var selectedFuelType: FuelType = .gasolina95
    @State private var fuelTankLiters: Double = 50

    var body: some View {
        TabView(selection: $selectedPage) {
            // 1) Introducción
            IntroductionView { go(to: 1) }
                .tag(0)

            // 2) Ubicación (opcional)
            GPSActivationView { go(to: 2) }
                .tag(1)

            // 3) Combustible y depósito
            FuelSelectionView(selectedFuelType: $selectedFuelType, fuelTankLiters: $fuelTankLiters) {
                viewModel.selectedFuelType = selectedFuelType
                viewModel.fuelTankLiters = fuelTankLiters
                onboardingCompleted = true
            }
            .tag(2)
        }
        .tabViewStyle(.page(indexDisplayMode: .always))
        .indexViewStyle(.page(backgroundDisplayMode: .always))
        .onAppear {
            // Los puntos blancos por defecto apenas se ven sobre fondo claro
            UIPageControl.appearance().currentPageIndicatorTintColor = .systemGreen
            UIPageControl.appearance().pageIndicatorTintColor = .systemGray3
        }
        // Al conceder el permiso se avanza solo
        .onChange(of: viewModel.locationAuthorized) { _, authorized in
            if authorized && selectedPage == 1 { go(to: 2) }
        }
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
        .tint(.green)
        .padding(.horizontal)
    }
}

#Preview {
    OnboardingView()
        .environmentObject(GasolinerasViewModel())
}
