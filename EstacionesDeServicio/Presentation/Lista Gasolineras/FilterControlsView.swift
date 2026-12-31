import SwiftUI

struct FilterControlsView: View {
    @EnvironmentObject var viewModel: GasolinerasViewModel
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Orden y estado de los datos solo tienen sentido sobre la lista
    var showsListOptions: Bool

    @State private var showsNetworks = false

    static let radiusOptions: [Double] = [2, 5, 10, 25, 50, 100]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { primaryControls }
                VStack(alignment: .leading, spacing: 4) { primaryControls }
            }

            if viewModel.onlyOpen || viewModel.showOnlyFavorites || !viewModel.networkFilter.isEmpty {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { activeFilters }
                    VStack(alignment: .leading, spacing: 4) { activeFilters }
                }
            }

            if let place = viewModel.place {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        placeLabel(place)
                        Spacer(minLength: 8)
                        resetPlace
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        placeLabel(place)
                        resetPlace
                    }
                }
                .font(.subheadline)
            }

            if viewModel.isPartial {
                let zone = viewModel.isRefreshing ? "Mostrando tu zona. Cargando el resto de España…" : "Solo se ha podido cargar tu zona"
                Label(viewModel.partialDate.map { "\(zone) Precios \(Format.priceAge($0))." } ?? zone,
                      systemImage: viewModel.isRefreshing ? "arrow.down.circle" : "wifi.exclamationmark")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if viewModel.refreshFailed || viewModel.sourceEmpty || (!typeSize.isAccessibilitySize && (showsListOptions || viewModel.isLoading || viewModel.lastUpdated != nil)) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        status
                        if showsSort {
                            Spacer(minLength: 8)
                            sortMenu
                        }
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        status
                        if showsSort { sortMenu }
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
        .sheet(isPresented: $showsNetworks) { NetworkFilterView().environmentObject(viewModel) }
    }

    private func placeLabel(_ place: Place) -> some View {
        Label("Cerca de \(place.name)", systemImage: "mappin.and.ellipse")
            .foregroundStyle(.secondary)
    }

    private var resetPlace: some View {
        Button {
            viewModel.explore(nil)
        } label: {
            Text("Volver a mi zona")
                .frame(minHeight: 44)
        }
    }

    private var showsSort: Bool { showsListOptions && !typeSize.isAccessibilitySize }

    @ViewBuilder
    private var primaryControls: some View {
        Menu {
            Picker("Combustible", selection: $viewModel.selectedFuelType) {
                ForEach(viewModel.availableFuels) { Text($0.displayName).tag($0) }
            }
        } label: {
            chip(viewModel.selectedFuelType.displayName, icon: "fuelpump")
        }
        .accessibilityLabel("Combustible")
        .accessibilityValue(viewModel.selectedFuelType.displayName)

        Menu {
            Picker("Radio de búsqueda", selection: $viewModel.radius) {
                ForEach(Self.radiusOptions, id: \.self) { Text("\(Int($0)) km").tag($0) }
            }
            Toggle("Solo abiertas", isOn: $viewModel.onlyOpen)
            Toggle("Solo favoritas", isOn: $viewModel.showOnlyFavorites)
            Button("Cadenas…", systemImage: "fuelpump") { showsNetworks = true }
            if typeSize.isAccessibilitySize {
                if showsListOptions { sortPicker }
                if let updated = viewModel.lastUpdated {
                    Text("Precios \(Format.priceAge(updated))")
                }
            }
        } label: {
            chip(typeSize.isAccessibilitySize ? "Filtros" : "Filtros · \(Int(viewModel.radius)) km",
                 icon: "line.3.horizontal.decrease")
        }
        .accessibilityLabel("Filtros")
        .accessibilityValue("Radio de \(Int(viewModel.radius)) kilómetros")
    }

    @ViewBuilder
    private var activeFilters: some View {
        if viewModel.onlyOpen {
            clearFilter("Solo abiertas") { viewModel.onlyOpen = false }
        }
        if viewModel.showOnlyFavorites {
            clearFilter("Solo favoritas") { viewModel.showOnlyFavorites = false }
        }
        if !viewModel.networkFilter.isEmpty && !viewModel.showOnlyFavorites {
            clearFilter(viewModel.networkFilter.count == 1 ? "1 cadena" : "\(viewModel.networkFilter.count) cadenas") {
                viewModel.networkFilter = []
            }
        }
    }

    private func clearFilter(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: "xmark")
                .font(.subheadline)
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(Color.accentColor.opacity(0.12), in: Capsule())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.accentColor)
        .accessibilityLabel("Quitar filtro: \(title)")
    }

    @ViewBuilder
    private var status: some View {
        if viewModel.isLoading {
            Text("Cargando precios…")
        } else if let updated = viewModel.lastUpdated {
            HStack(spacing: 6) {
                if viewModel.isRefreshing {
                    ProgressView()
                        .controlSize(.mini)
                        .accessibilityLabel("Actualizando precios")
                } else if viewModel.refreshFailed || viewModel.sourceEmpty {
                    Image(systemName: viewModel.sourceEmpty ? "exclamationmark.triangle" : "wifi.exclamationmark")
                        .foregroundStyle(.orange)
                        .accessibilityHidden(true)
                }
                let prefix = viewModel.sourceEmpty ? "Ministerio sin datos · precios"
                    : viewModel.refreshFailed ? "Sin actualizar · precios" : "Precios"
                Text("\(prefix) \(Format.priceAge(updated))")
            }
        }
    }

    private var sortMenu: some View {
        Menu {
            sortPicker
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "arrow.up.arrow.down")
                Text(viewModel.sortOption.displayName)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.accentColor)
            .frame(minHeight: 44)
        }
        .accessibilityLabel("Ordenar por \(viewModel.sortOption.displayName)")
    }

    private var sortPicker: some View {
        Picker("Ordenar por", selection: $viewModel.sortOption) {
            ForEach(SortOption.allCases) { Text($0.displayName).tag($0) }
        }
    }

    private func chip(_ title: String, icon: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
            Text(title)
            Image(systemName: "chevron.down").font(.caption2)
        }
        .font(.subheadline.weight(.semibold))
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        .background(Color.accentColor.opacity(0.12), in: Capsule())
    }
}
