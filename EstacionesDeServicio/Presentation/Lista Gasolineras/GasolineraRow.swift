import SwiftUI

struct GasolineraRow: View {
    @EnvironmentObject var viewModel: GasolinerasViewModel
    let gasolinera: Gasolinera?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let fuel = viewModel.selectedFuelType
        let price = gasolinera == nil ? 1.0 : gasolinera?.price(for: fuel)

        // Con texto muy grande el precio pasa debajo para no partirse
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))

        layout {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    if let gasolinera {
                        BrandBadge(brand: gasolinera.brand, size: 28)
                    } else {
                        RoundedRectangle(cornerRadius: 6)
                            .fill(.quaternary)
                            .frame(width: 28, height: 28)
                    }
                    Text(gasolinera?.rotulo ?? "Gasolinera")
                        .font(.headline)
                        .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                    if let gasolinera, viewModel.favoriteIDs.contains(gasolinera.id) {
                        Image(systemName: "heart.fill")
                            .font(.caption)
                            .foregroundStyle(.pink)
                            .accessibilityLabel("Favorita")
                    }
                }
                Text(gasolinera?.ubicacion ?? "Calle de la estación, 12")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) { stationStatus }
                    VStack(alignment: .leading, spacing: 4) { stationStatus }
                }
            }

            if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }

            VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 3) {
                if let price {
                    Text(Format.unitPrice(price, fuel: viewModel.selectedFuelType))
                        .font(.title3.bold().monospacedDigit())
                    if let gasolinera { ListPriceText(list: gasolinera.listPrice(for: viewModel.selectedFuelType), price: price) }
                    if viewModel.sortOption == .realCost,
                       let total = gasolinera == nil ? 50 : gasolinera.flatMap({ viewModel.realCost(of: $0) }) {
                        Text("≈ \(Format.euros(total)) con desvío")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text("Sin \(viewModel.selectedFuelType.displayName)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .layoutPriority(1)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var stationStatus: some View {
        if let distance = gasolinera == nil ? 1000 : gasolinera?.distancia {
            tag(Format.distance(distance), icon: "location.fill")
                .foregroundStyle(.secondary)
        }
        if gasolinera == nil || gasolinera?.horario == "L-D: 24H" {
            tag("24 h", icon: "clock")
                .foregroundStyle(.secondary)
        } else if let open = gasolinera?.isOpen() {
            tag(open ? "Abierta" : "Cerrada", icon: "clock")
                .foregroundStyle(open ? Color.secondary : Color.red)
        }
    }

    private func tag(_ text: String, icon: String) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon)
            Text(text)
        }
        .font(.caption.weight(.medium))
    }
}
