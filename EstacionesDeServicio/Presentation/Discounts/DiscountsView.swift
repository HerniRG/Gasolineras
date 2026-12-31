import SwiftUI

/// Ajustes > Mis descuentos
struct DiscountsView: View {
    @EnvironmentObject var viewModel: GasolinerasViewModel
    @State private var editing: Discount?
    @State private var isAdding = false

    var body: some View {
        List {
            if viewModel.discounts.isEmpty {
                Text("Añade el descuento de tu tarjeta o de tu empresa y verás lo que pagas tú. Para una sola gasolinera, hazlo desde su ficha.")
                    .foregroundStyle(.secondary)
            }
            section("Gasolineras", scope: .station)
            section("Cadenas", scope: .network)
            Section {
                Button("Añadir descuento a una cadena", systemImage: "plus") { isAdding = true }
            } footer: {
                Text("Los descuentos no se suman. El de una gasolinera concreta manda sobre el de su cadena.")
            }
        }
        .navigationTitle("Mis descuentos")
        .sheet(item: $editing) { discount in
            let station = discount.scope == .station ? viewModel.gasolineras.first { $0.id == discount.target } : nil
            DiscountEditorView(station: station, network: station?.network ?? network(of: discount),
                               existing: discount, fuel: viewModel.selectedFuelType)
                .environmentObject(viewModel)
        }
        .sheet(isPresented: $isAdding) {
            NewNetworkDiscountView()
                .environmentObject(viewModel)
        }
    }

    private func network(of discount: Discount) -> StationNetwork {
        StationNetwork(id: discount.scope == .network ? discount.target : "", name: discount.name)
    }

    @ViewBuilder
    private func section(_ title: String, scope: Discount.Scope) -> some View {
        let items = viewModel.discounts.filter { $0.scope == scope }
        if !items.isEmpty {
            Section(title) {
                ForEach(items) { discount in
                    Button { editing = discount } label: {
                        HStack(spacing: 12) {
                            BrandBadge(brand: Brand.from(rotulo: discount.name), size: 30)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(discount.name).foregroundStyle(Color.primary)
                                if let detail = discount.detail {
                                    Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                            }
                            Spacer()
                            Text(discount.isActive ? discount.label : "Desactivado")
                                .foregroundStyle(discount.isActive ? Color.accentColor : .secondary)
                        }
                    }
                    .swipeActions {
                        Button("Quitar", role: .destructive) { viewModel.removeDiscount(discount.id) }
                    }
                }
            }
        }
    }
}

/// Elige la cadena y después rellena el descuento
private struct NewNetworkDiscountView: View {
    @EnvironmentObject var viewModel: GasolinerasViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var chosen: StationNetwork?

    var body: some View {
        NavigationStack {
            NetworkList { network, _ in
                Button { chosen = network } label: { NetworkLabel(network: network) }
            }
            .navigationTitle("Elige la cadena")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
            }
            .sheet(item: $chosen, onDismiss: { dismiss() }) { network in
                DiscountEditorView(station: nil, network: network,
                                   existing: viewModel.discounts.first { $0.id == "network:\(network.id)" })
                    .environmentObject(viewModel)
            }
        }
    }
}

/// Filtro de la lista, el mapa y la ruta
struct NetworkFilterView: View {
    @EnvironmentObject var viewModel: GasolinerasViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            NetworkList { network, count in
                let selected = viewModel.networkFilter.contains(network.id)
                Button {
                    if selected {
                        viewModel.networkFilter.remove(network.id)
                    } else {
                        viewModel.networkFilter.insert(network.id)
                    }
                } label: {
                    HStack {
                        NetworkLabel(network: network)
                        Spacer()
                        Text("\(count)").font(.caption).foregroundStyle(Color.secondary)
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(selected ? Color.accentColor : .secondary)
                    }
                }
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
            .navigationTitle("Cadenas")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Ver todas") { viewModel.networkFilter = []; dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Listo") { dismiss() }
                }
            }
        }
    }
}

private struct NetworkLabel: View {
    let network: StationNetwork

    var body: some View {
        HStack(spacing: 12) {
            BrandBadge(brand: network.brand, size: 30)
            Text(network.name).foregroundStyle(Color.primary)
        }
    }
}

private struct NetworkList<Row: View>: View {
    @EnvironmentObject var viewModel: GasolinerasViewModel
    @ViewBuilder let row: (StationNetwork, Int) -> Row
    @State private var all: [(network: StationNetwork, count: Int)] = []
    @State private var query = ""

    var body: some View {
        List(all.filter { query.isEmpty || $0.network.name.localizedStandardContains(query) }, id: \.network.id) {
            row($0.network, $0.count)
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Buscar cadena")
        .onAppear { all = viewModel.networks() }
    }
}
