import SwiftUI

struct FilterControlsView: View {
    @EnvironmentObject var viewModel: GasolinerasViewModel
    /// Orden y estado de los datos solo tienen sentido sobre la lista
    var showsListOptions: Bool

    static let radiusOptions: [Double] = [2, 5, 10, 25, 50, 100]

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Menu {
                    Picker("Combustible", selection: $viewModel.selectedFuelType) {
                        ForEach(viewModel.availableFuels) { Text($0.displayName).tag($0) }
                    }
                } label: {
                    chip(viewModel.selectedFuelType.displayName) { MDIcon(name: viewModel.selectedFuelType.iconName, size: 18) }
                }

                Menu {
                    Picker("Radio", selection: $viewModel.radius) {
                        ForEach(Self.radiusOptions, id: \.self) { Text("\(Int($0)) km").tag($0) }
                    }
                } label: {
                    chip("\(Int(viewModel.radius)) km") { Image(systemName: "scope") }
                }

                toggle("Abiertas", icon: "clock", isOn: $viewModel.onlyOpen)
                toggle("Favoritas", icon: viewModel.showOnlyFavorites ? "heart.fill" : "heart", isOn: $viewModel.showOnlyFavorites)

                Spacer(minLength: 0)
            }

            if let place = viewModel.place {
                HStack {
                    Label("Cerca de \(place.name)", systemImage: "mappin.and.ellipse")
                        .lineLimit(1)
                    Spacer()
                    Button("Volver a mi zona") { viewModel.explore(nil) }
                }
                .font(.subheadline)
            }

            if showsListOptions {
                Picker("Ordenar por", selection: $viewModel.sortOption) {
                    ForEach(SortOption.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
            }

            if viewModel.isPartial {
                Label(viewModel.isRefreshing ? "Mostrando tu zona. Cargando el resto de España…" : "Solo se ha podido cargar tu zona",
                      systemImage: viewModel.isRefreshing ? "arrow.down.circle" : "wifi.exclamationmark")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if let updated = viewModel.lastUpdated {
                HStack {
                    if viewModel.refreshFailed {
                        Label("No se pudo actualizar", systemImage: "wifi.exclamationmark")
                            .foregroundStyle(.orange)
                    }
                    Text("Precios de \(updated, format: .relative(presentation: .named))")
                    if viewModel.isRefreshing {
                        ProgressView()
                            .controlSize(.mini)
                            .accessibilityLabel("Actualizando precios")
                    }
                    Spacer()
                    if showsListOptions, let average = viewModel.averagePrice {
                        Text("Media \(Format.price(average))")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
        // La barra de filtros no debe comerse la pantalla ni recortar sus etiquetas
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private func toggle(_ title: String, icon: String, isOn: Binding<Bool>) -> some View {
        Button { isOn.wrappedValue.toggle() } label: {
            Image(systemName: icon)
                .font(.subheadline.weight(.semibold))
                .frame(width: 36, height: 36)
                .foregroundStyle(isOn.wrappedValue ? Color.white : Color.accentColor)
                .background(isOn.wrappedValue ? Color.accentColor : Color.accentColor.opacity(0.12), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Solo \(title.lowercased())")
        .accessibilityAddTraits(isOn.wrappedValue ? .isSelected : [])
    }

    private func chip<Icon: View>(_ title: String, @ViewBuilder icon: () -> Icon) -> some View {
        HStack(spacing: 6) {
            icon()
            Text(title).lineLimit(1).minimumScaleFactor(0.75)
            Image(systemName: "chevron.down").font(.caption2)
        }
        .font(.subheadline.weight(.semibold))
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.accentColor.opacity(0.12), in: Capsule())
    }
}
