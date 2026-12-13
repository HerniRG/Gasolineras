import SwiftUI

struct GasolinerasListView: View {
    @EnvironmentObject var viewModel: GasolinerasViewModel
    let onFavoriteSaved: (String) -> Void
    let onSearch: () -> Void

    var body: some View {
        if viewModel.referenceLocation == nil && !viewModel.showOnlyFavorites {
            ContentUnavailableView {
                if viewModel.locationAuthorized {
                    ProgressView("Buscando tu ubicación…")
                } else {
                    Label("Sin ubicación", systemImage: "location.slash")
                }
            } description: {
                Text("Puedes consultar los precios de cualquier ciudad.")
            } actions: {
                Button("Buscar por ciudad", action: onSearch)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                if !viewModel.locationAuthorized {
                    Button(viewModel.locationDenied ? "Abrir Ajustes" : "Usar mi ubicación") {
                        viewModel.locationDenied ? viewModel.openSettings() : viewModel.requestLocationPermission()
                    }
                    .controlSize(.large)
                }
            }
        } else if viewModel.filteredGasolineras.isEmpty {
            emptyResults
        } else {
            List(viewModel.filteredGasolineras) { gasolinera in
                NavigationLink(destination: GasolineraDetailView(gasolinera: gasolinera)) {
                    GasolineraRow(gasolinera: gasolinera)
                }
                .swipeActions {
                    Button {
                        viewModel.toggleFavorite(gasolinera)
                        if viewModel.favoriteIDs.contains(gasolinera.id) {
                            onFavoriteSaved(gasolinera.id)
                        }
                    } label: {
                        Label(viewModel.favoriteIDs.contains(gasolinera.id) ? "Quitar" : "Favorita",
                              systemImage: viewModel.favoriteIDs.contains(gasolinera.id) ? "heart.slash" : "heart")
                    }
                    .tint(.pink)
                }
            }
            .listStyle(.plain)
            .refreshable { await viewModel.refresh() }
        }
    }
    private var emptyResults: some View {
        ContentUnavailableView {
            Label(viewModel.showOnlyFavorites ? "Sin favoritas que mostrar" : "Sin resultados en esta zona",
                  systemImage: viewModel.showOnlyFavorites ? "heart" : "fuelpump.slash")
        } description: {
            if viewModel.showOnlyFavorites && viewModel.favoriteIDs.isEmpty {
                Text("Pulsa el corazón en la ficha de una gasolinera para guardarla.")
            } else {
                Text(viewModel.selectedFuelType.displayName)
            }
        } actions: {
            if viewModel.onlyOpen && viewModel.hasResultsIncludingClosed {
                Button("Incluir cerradas") { viewModel.onlyOpen = false }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            } else if let radius = viewModel.nextRadiusWithResults {
                Button("Ampliar a \(Int(radius)) km") { viewModel.radius = radius }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            } else if viewModel.showOnlyFavorites {
                Button("Ver todas") { viewModel.showOnlyFavorites = false }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            }
            Button("Buscar otra zona", action: onSearch)
                .controlSize(.large)
        }
    }

}
