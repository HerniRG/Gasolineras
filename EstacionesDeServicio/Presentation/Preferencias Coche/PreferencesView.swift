import SwiftUI

struct PreferencesView: View {
    @EnvironmentObject var viewModel: GasolinerasViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Combustible") {
                    FuelSelectionGrid(selectedFuelType: $viewModel.selectedFuelType)
                        .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                }

                Section {
                    slider("Depósito", value: $viewModel.fuelTankLiters, range: 10...100, step: 1,
                           text: "\(Int(viewModel.fuelTankLiters)) L")
                    slider("Consumo", value: $viewModel.consumption, range: 3...20, step: 0.5,
                           text: "\(viewModel.consumption.formatted()) L/100 km")
                } header: {
                    Text("Tu coche")
                } footer: {
                    Text("Se usan para calcular el coste de llenado y el coste real con desvío.")
                }

                Section("Datos") {
                    if let updated = viewModel.lastUpdated {
                        LabeledContent("Última actualización", value: updated.formatted(date: .abbreviated, time: .shortened))
                    }
                    Button("Actualizar precios ahora") { Task { await viewModel.refresh() } }
                        .disabled(viewModel.isRefreshing)
                    Text("Fuente: Ministerio para la Transición Ecológica y el Reto Demográfico.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Preferencias")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Cerrar") { dismiss() }
                }
            }
        }
    }

    private func slider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, step: Double, text: String) -> some View {
        VStack(alignment: .leading) {
            LabeledContent(title, value: text)
            Slider(value: value, in: range, step: step)
                .accessibilityLabel(title)
                .accessibilityValue(text)
        }
    }
}

#Preview {
    PreferencesView()
        .environmentObject(GasolinerasViewModel())
}
