import SwiftUI

/// Depósito y consumo: eligiendo un tipo de coche o escribiendo los datos propios
struct VehicleDataView: View {
    @Binding var liters: Double
    @Binding var consumption: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Menu {
                ForEach(CarType.allCases) { type in
                    Button {
                        liters = type.liters
                        consumption = type.consumption
                    } label: {
                        Text(type.rawValue)
                    }
                    .accessibilityLabel("\(type.rawValue): \(Int(type.liters)) litros y \(type.consumption.formatted()) litros cada 100 kilómetros")
                }
            } label: {
                Label("Usar datos orientativos", systemImage: "car")
                    .font(.subheadline)
                    .frame(minHeight: 44)
            }

            NumberRow(title: "Depósito", unit: "L", value: $liters, range: CarType.litersRange, step: 1)
            NumberRow(title: "Consumo", unit: "L/100 km", value: $consumption, range: CarType.consumptionRange, step: 0.1)
        }
        .sensoryFeedback(.selection, trigger: liters)
    }
}

private struct NumberRow: View {
    let title: String
    let unit: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double

    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var text = ""
    @FocusState private var editing: Bool

    private var formatted: String {
        value.formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "es_ES")))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            layout { fields }
            Slider(value: $value, in: range, step: step)
                .accessibilityLabel(title)
                .accessibilityValue("\(formatted) \(unit)")
            if editing && !text.isEmpty && CarType.parse(text, in: range) == nil {
                Text("Escribe un valor entre \(Int(range.lowerBound)) y \(Int(range.upperBound)).")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .onAppear { text = formatted }
        .onChange(of: value) { if !editing { text = formatted } }
        .onChange(of: editing) { _, isEditing in
            text = isEditing ? "" : formatted
        }
        .onChange(of: text) { _, new in
            if editing, let number = CarType.parse(new, in: range) { value = number }
        }
    }

    private var layout: AnyLayout {
        typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
    }

    @ViewBuilder
    private var fields: some View {
        Text(title)
        HStack {
            TextField(title, text: $text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .focused($editing)
                .frame(minWidth: 64, idealWidth: 76, maxWidth: 120, minHeight: 44)
                .padding(.horizontal, 8)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
            Text(unit).foregroundStyle(.secondary)
            if editing {
                Button("Listo") { editing = false }
                    .buttonStyle(.borderless)
                    .frame(minHeight: 44)
            }
        }
    }
}

#Preview {
    VehicleDataView(liters: .constant(50), consumption: .constant(6.5))
        .padding()
}
