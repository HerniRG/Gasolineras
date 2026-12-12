import SwiftUI

struct GasolineraRow: View {
    @EnvironmentObject var viewModel: GasolinerasViewModel
    let gasolinera: Gasolinera
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let price = gasolinera.price(for: viewModel.selectedFuelType)

        // Con texto muy grande el precio pasa debajo para no partirse
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))

        layout {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    if let brand = gasolinera.brand { BrandBadge(brand: brand, size: 28) }
                    Text(gasolinera.rotulo)
                        .font(.headline)
                        .lineLimit(1)
                    if viewModel.favoriteIDs.contains(gasolinera.id) {
                        Image(systemName: "heart.fill")
                            .font(.caption)
                            .foregroundStyle(.pink)
                            .accessibilityLabel("Favorita")
                    }
                }
                Text(gasolinera.ubicacion)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                HStack(spacing: 10) {
                    if let distance = gasolinera.distancia {
                        tag(Format.distance(distance), icon: "location.fill")
                            .foregroundStyle(.secondary)
                    }
                    if gasolinera.horario == "L-D: 24H" {
                        tag("24 h", icon: "clock")
                            .foregroundStyle(.secondary)
                    } else if let open = gasolinera.isOpen() {
                        tag(open ? "Abierta" : "Cerrada", icon: "clock")
                            .foregroundStyle(open ? Color.secondary : Color.red)
                    }
                }
                if viewModel.cheapestIDs.contains(gasolinera.id) {
                    tag("Mejor precio", icon: "star.fill")
                        .foregroundStyle(Color.accentColor)
                }
            }

            if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }

            VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 3) {
                if let price {
                    Text(Format.price(price))
                        .font(.title3.bold().monospacedDigit())
                    if viewModel.sortOption == .realCost, let total = viewModel.realCost(of: gasolinera) {
                        Text("≈ \(Format.euros(total)) con desvío")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("\(Format.euros(price * viewModel.fuelTankLiters)) el depósito")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if let average = viewModel.averagePrice, gasolinera.distancia.map({ $0 <= viewModel.radius * 1000 }) == true {
                        Text(Format.difference(price - average))
                            .font(.caption2)
                            .foregroundStyle(price <= average ? Color.accentColor : .red)
                    }
                } else {
                    Text("Sin \(viewModel.selectedFuelType.displayName)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    // Es otro combustible (en Repsol, el Nexa), no un Premium; solo se enseña su precio como alternativa
                    if viewModel.selectedFuelType == .gasoleoPremium, let renewable = gasolinera.precioDieselRenovable {
                        Text("Diésel Renovable: \(Format.price(renewable))")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .layoutPriority(1)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }

    private func tag(_ text: String, icon: String) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon)
            Text(text)
        }
        .font(.caption.weight(.medium))
        .lineLimit(1)
        .fixedSize()
    }
}
