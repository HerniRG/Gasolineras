import SwiftUI

struct GasolinerasListView: View {
    @EnvironmentObject var viewModel: GasolinerasViewModel
    let onFavoriteSaved: (String) -> Void

    var body: some View {
        if viewModel.referenceLocation == nil && !viewModel.showOnlyFavorites {
            if viewModel.locationAuthorized {
                ProgressView("Buscando tu ubicación…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ContentUnavailableView {
                    Label("Sin ubicación", systemImage: "location.slash")
                } description: {
                    Text("Activa la ubicación para ver las gasolineras cercanas. También puedes usar el mapa o el buscador.")
                } actions: {
                    Button(viewModel.locationDenied ? "Abrir Ajustes" : "Activar ubicación") {
                        viewModel.locationDenied ? viewModel.openSettings() : viewModel.requestLocationPermission()
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        } else if viewModel.filteredGasolineras.isEmpty {
            if viewModel.showOnlyFavorites {
                ContentUnavailableView(
                    "Sin favoritas que mostrar",
                    systemImage: "heart",
                    description: Text("Desliza una gasolinera o abre su ficha para guardarla. Revisa también los filtros.")
                )
            } else {
                ContentUnavailableView(
                    "No hay gasolineras en este radio",
                    systemImage: "fuelpump.slash",
                    description: Text("Amplía la distancia, cambia de combustible o quita el filtro de abiertas.")
                )
            }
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
}
