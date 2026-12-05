import SwiftUI

struct FuelSelectionView: View {
    @Binding var selectedFuelType: FuelType
    @Binding var fuelTankLiters: Double
    @Binding var consumption: Double
    var onFinish: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            ScrollView {
                VStack(spacing: 10) {
                    Text("Tu combustible y vehículo")
                        .font(.title.bold())
                        .multilineTextAlignment(.center)
                        .padding(.top)

                    Text("Elige el que repostas habitualmente. Podrás cambiarlo cuando quieras.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)

                    // Cuadrícula de Selección
                    FuelSelectionGrid(selectedFuelType: $selectedFuelType)

                    Text("¿Qué vehículo tienes?")
                        .font(.headline)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 8)
                    VehicleDataView(liters: $fuelTankLiters, consumption: $consumption)
                }
                .padding(.horizontal)
                .padding(.bottom)
            }
            .scrollDismissesKeyboard(.interactively)

            // El botón queda fijo, por encima de los puntos de página
            OnboardingButton(title: "Siguiente", action: onFinish)
                .padding(.horizontal)
                .padding(.bottom, 60)
        }
    }
}
