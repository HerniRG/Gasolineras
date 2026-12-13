import SwiftUI
import MapKit

struct SearchView: View {
    @EnvironmentObject var viewModel: GasolinerasViewModel
    @Environment(\.dismiss) var dismiss
    @State private var searchText: String = ""
    @StateObject private var places = PlaceSearch()
    @State private var resolution: Task<Void, Never>?
    @State private var placeFailed = false

    @FocusState private var isSearchFieldFocused: Bool

    private var query: String { searchText.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        NavigationStack {
            List {
                if query.isEmpty {
                    if !viewModel.favoriteStations.isEmpty {
                        Section("Tus favoritas") { rows(viewModel.favoriteStations) }
                    }
                } else {
                    if !places.suggestions.isEmpty {
                        Section("Ver gasolineras cerca de…") {
                            ForEach(places.suggestions, id: \.self) { suggestion in
                                Button { choose(suggestion) } label: { SuggestionRow(suggestion: suggestion) }
                                    .disabled(resolution != nil)
                            }
                            if resolution != nil {
                                ProgressView("Buscando ese lugar…")
                            }
                            if placeFailed {
                                Text("No se pudo localizar ese lugar. Inténtalo de nuevo.")
                                    .font(.caption)
                                    .foregroundStyle(.red)
                            }
                        }
                    }
                    if viewModel.searchedQuery == query && !viewModel.globalSearchResults.isEmpty {
                        Section("Gasolineras") { rows(viewModel.globalSearchResults) }
                    }
                }
            }
            .listStyle(.plain)
            .overlay { emptyState }
            .navigationTitle("Buscar")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "Ciudad, dirección o gasolinera")
            .searchFocused($isSearchFieldFocused)
            .autocorrectionDisabled()
            .onChange(of: query) { _, newValue in
                resolution?.cancel()
                resolution = nil
                viewModel.performGlobalSearch(query: newValue)
                places.update(newValue)
                placeFailed = false
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Cerrar") { dismiss() }
                }
            }
            .defaultFocus($isSearchFieldFocused, true)
            .onAppear { viewModel.performGlobalSearch(query: query) }
            .onDisappear {
                resolution?.cancel()
                resolution = nil
            }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if query.isEmpty {
            if viewModel.favoriteStations.isEmpty {
                ContentUnavailableView("Busca dónde repostar", systemImage: "magnifyingglass",
                                       description: Text("Escribe una ciudad o una dirección para ver sus precios, o el nombre de una gasolinera."))
            }
        } else if places.suggestions.isEmpty && (viewModel.searchedQuery != query || viewModel.globalSearchResults.isEmpty) {
            if places.isSearching || viewModel.searchedQuery != query {
                ProgressView("Buscando…")
                    .allowsHitTesting(false)
            } else {
                ContentUnavailableView.search(text: query)
            }
        }
    }

    private func rows(_ stations: [Gasolinera]) -> some View {
        ForEach(stations) { gasolinera in
            NavigationLink(destination: GasolineraDetailView(gasolinera: gasolinera)) {
                GasolineraRow(gasolinera: gasolinera)
            }
        }
    }

    private func choose(_ suggestion: MKLocalSearchCompletion) {
        placeFailed = false
        resolution = Task {
            let place = await places.resolve(suggestion)
            guard !Task.isCancelled else { return }
            resolution = nil
            if let place {
                viewModel.explore(place)
                dismiss()
            } else {
                placeFailed = true
            }
        }
    }
}
