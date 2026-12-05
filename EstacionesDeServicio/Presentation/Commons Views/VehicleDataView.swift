import SwiftUI

/// Depósito y consumo: eligiendo un tipo de coche o escribiendo los datos propios
struct VehicleDataView: View {
    @Binding var liters: Double
    @Binding var consumption: Double

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            let selected = CarType.matching(liters: liters, consumption: consumption)

            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(CarType.allCases) { type in
                    Button {
                        liters = type.liters
                        consumption = type.consumption
                    } label: {
                        VStack(spacing: 3) {
                            MDIcon(name: type.iconName, size: 32)
                                .foregroundStyle(selected == type ? Color.white : Color.accentColor)
                            Text(type.rawValue)
                                .font(.subheadline.weight(.semibold))
                            Text("\(Int(type.liters)) L · \(type.consumption.formatted(.number.locale(Locale(identifier: "es_ES"))))")
                                .font(.caption2)
                                .opacity(0.7)
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 88)
                        .foregroundStyle(selected == type ? Color.white : Color.primary)
                        .background(selected == type ? Color.accentColor : Color.gray.opacity(0.15),
                                    in: RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(type.rawValue): \(Int(type.liters)) litros, \(type.consumption.formatted()) litros cada 100 kilómetros")
                    .accessibilityAddTraits(selected == type ? .isSelected : [])
                }
            }

            Text(selected == nil ? "Datos puestos a mano." : "Depósito y consumo (L/100 km). Valores orientativos: escribe los tuyos si los conoces. Si no sueles llenar, pon los litros que echas.")
                .font(.footnote)
                .foregroundStyle(.secondary)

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

    @State private var text = ""
    @FocusState private var editing: Bool

    private var formatted: String {
        value.formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "es_ES")))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                TextField(title, text: $text)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .focused($editing)
                    .frame(width: 70)
                    .padding(.vertical, 6)
                    .padding(.horizontal, 8)
                    .background(Color.gray.opacity(0.15), in: RoundedRectangle(cornerRadius: 8))
                Text(unit).foregroundStyle(.secondary)
                // El teclado numérico no tiene tecla para cerrarlo
                if editing {
                    Button("Listo") { editing = false }
                        .buttonStyle(.borderless)
                        .fontWeight(.semibold)
                }
            }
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
            // Al empezar se vacía para escribir directamente el dato nuevo
            text = isEditing ? "" : formatted
        }
        .onChange(of: text) { _, new in
            if editing, let number = CarType.parse(new, in: range) { value = number }
        }
    }
}

#Preview {
    VehicleDataView(liters: .constant(50), consumption: .constant(6.5))
        .padding()
}
