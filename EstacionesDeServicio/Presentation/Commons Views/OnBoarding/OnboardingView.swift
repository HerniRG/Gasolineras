// OnboardingView.swift
import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject var viewModel: GasolinerasViewModel

    @AppStorage("onboardingCompleted") private var onboardingCompleted = false

    @State private var selectedFuelType: FuelType = .gasolina95
    let onSearch: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("¿Qué combustible usas?")
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)
                FuelSelectionGrid(selectedFuelType: $selectedFuelType)
            }
            .padding()
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 8) {
                OnboardingButton(title: "Usar mi ubicación") {
                    finish()
                    if !viewModel.locationDenied && !viewModel.locationAuthorized {
                        viewModel.requestLocationPermission()
                    }
                }
                Button("Buscar por ciudad") {
                    finish()
                    onSearch()
                }
                .controlSize(.large)
                .frame(minHeight: 44)
            }
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(.bar)
        }
        .onAppear { selectedFuelType = viewModel.selectedFuelType }
    }

    private func finish() {
        viewModel.selectedFuelType = selectedFuelType
        UserDefaults.standard.set(WhatsNewView.version, forKey: WhatsNewView.seenKey)
        onboardingCompleted = true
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
    OnboardingView { }
        .environmentObject(GasolinerasViewModel())
}
