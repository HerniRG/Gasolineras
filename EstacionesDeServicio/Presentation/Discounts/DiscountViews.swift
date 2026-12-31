import SwiftUI

/// El precio oficial tachado, cuando el usuario paga menos.
/// Recibe los importes ya calculados: si consultara el descuento por su cuenta,
/// SwiftUI no la volvería a dibujar al ponerlo o quitarlo.
struct ListPriceText: View {
    let list: Double?
    let price: Double?

    var body: some View {
        if let list, let price, price < list {
            Text(Format.price(list))
                .strikethrough()
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .accessibilityLabel("Sin tu descuento, \(Format.price(list))")
        }
    }
}

/// En la ficha: el descuento que se está aplicando, o el botón para añadirlo
struct StationDiscountRow: View {
    let station: Gasolinera
    let fuel: FuelType
    @EnvironmentObject var viewModel: GasolinerasViewModel
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var isEditing = false
    @State private var shownCard: Discount?

    var body: some View {
        let discount = station.discount
        // En una fila si caben; con texto grande, una debajo de otra
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                                                  : AnyLayout(HStackLayout(spacing: 8))
        layout {
            Button { isEditing = true } label: {
                if let discount {
                    Label(discount.scope == .station ? "\(discount.label) en esta gasolinera"
                                                     : "\(discount.label) en \(discount.name)",
                          systemImage: "percent")
                } else {
                    Label("Añadir descuento", systemImage: "percent")
                }
            }
            if let discount, discount.card?.isEmpty == false {
                Button { shownCard = discount } label: {
                    Label("Tarjeta", systemImage: "barcode")
                        .accessibilityLabel("Enseñar tarjeta")
                }
            }
        }
        .buttonStyle(.bordered)
        .sheet(isPresented: $isEditing) {
            DiscountEditorView(station: station, network: station.network, existing: discount, fuel: fuel)
                .environmentObject(viewModel)
        }
        .sheet(item: $shownCard) { LoyaltyCardView(discount: $0) }
    }
}

struct DiscountEditorView: View {
    let station: Gasolinera?
    let network: StationNetwork
    var existing: Discount?
    var fuel: FuelType?

    @EnvironmentObject var viewModel: GasolinerasViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var scope = Discount.Scope.network
    @State private var kind = Discount.Kind.percent
    @State private var value: Double?
    @State private var isActive = true
    @State private var card = ""
    @State private var offersNetwork = true
    @FocusState private var typingValue: Bool

    private var target: String { scope == .station ? station?.id ?? existing?.target ?? "" : network.id }
    private var saved: Discount? { viewModel.discounts.first { $0.id == "\(scope.rawValue):\(target)" } }

    private var draft: Discount? {
        guard let value, value > 0, value < 100 else { return nil }
        let isStation = scope == .station
        return Discount(scope: scope, target: target,
                        name: isStation ? station?.rotulo ?? existing?.name ?? network.name : network.name,
                        detail: isStation ? station?.ubicacion ?? existing?.detail : nil,
                        kind: kind, value: value, isActive: isActive,
                        card: card.trimmingCharacters(in: .whitespaces).isEmpty ? nil : card.trimmingCharacters(in: .whitespaces))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if let station, offersNetwork {
                        Picker("Aplicar a", selection: $scope) {
                            Text("Todas las \(network.name)").tag(Discount.Scope.network)
                            Text("Solo esta gasolinera").tag(Discount.Scope.station)
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                        .accessibilityHint(station.ubicacion)
                    } else {
                        Text(station == nil && existing?.scope != .station ? "Todas las \(network.name)"
                                                                          : existing?.name ?? station?.rotulo ?? network.name)
                    }
                } header: {
                    Text("Dónde")
                } footer: {
                    if scope == .network, let members = network.members {
                        Text(members)
                    } else if scope == .network, let station,
                              viewModel.discounts.contains(where: { $0.id == "station:\(station.id)" && $0.isActive }) {
                        Text("Esta gasolinera tiene su propio descuento, que manda sobre el de la cadena.")
                    }
                }

                Section("Descuento") {
                    Picker("Tipo", selection: $kind) {
                        Text("Porcentaje").tag(Discount.Kind.percent)
                        Text("Céntimos por litro").tag(Discount.Kind.cents)
                    }
                    .pickerStyle(.segmented)
                    HStack {
                        TextField("0", value: $value, format: .number)
                            .keyboardType(.decimalPad)
                            .focused($typingValue)
                            .accessibilityLabel("Cantidad")
                        Text(kind == .percent ? "%" : "cts/l").foregroundStyle(.secondary)
                    }
                    if let station, let fuel, let list = station.listPrice(for: fuel), let draft {
                        LabeledContent("\(fuel.displayName) te saldría a", value: Format.price(draft.applied(to: list)))
                    }
                }

                Section {
                    TextField("Número de tarjeta", text: $card)
                        .keyboardType(.asciiCapable)
                        .autocorrectionDisabled()
                } header: {
                    Text("Tarjeta (opcional)")
                } footer: {
                    Text("Para enseñar su código en caja. Se guarda solo en este iPhone.")
                }

                if saved != nil {
                    Section {
                        Toggle("Activado", isOn: $isActive)
                        Button("Quitar descuento", role: .destructive) {
                            if let saved { viewModel.removeDiscount(saved.id) }
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle("Descuento")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        if let draft { viewModel.saveDiscount(draft) }
                        dismiss()
                    }
                    .disabled(draft == nil)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Hecho") { typingValue = false }
                }
            }
            .onAppear {
                // Un rótulo con una sola gasolinera no es una cadena
                if station != nil && network.brand == nil {
                    offersNetwork = viewModel.networks().contains { $0.network.id == network.id }
                }
                // Por defecto a toda la cadena, que es lo habitual
                scope = existing?.scope ?? (offersNetwork ? .network : .station)
                load()
            }
            .onChange(of: scope) { load() }
        }
    }

    /// Lo que ya hubiera guardado para ese alcance
    private func load() {
        guard let saved else {
            isActive = true
            return
        }
        kind = saved.kind
        value = saved.value
        isActive = saved.isActive
        card = saved.card ?? ""
    }
}
