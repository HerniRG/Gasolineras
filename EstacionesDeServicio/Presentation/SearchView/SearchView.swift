import SwiftUI
import MapKit

struct SearchView: View {
    @EnvironmentObject var viewModel: GasolinerasViewModel
    @Environment(\.dismiss) var dismiss
    @State private var searchText: String = ""
    @StateObject private var places = PlaceSearch()
    @State private var isResolving = false
    @State private var placeFailed = false

    // Declarar una propiedad de enfoque
    @FocusState private var isSearchFieldFocused: Bool

    var body: some View {
        NavigationStack {
            VStack {
                // Barra de Búsqueda
                HStack {
                    TextField("Ciudad, dirección o gasolinera", text: $searchText)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                        .padding(.horizontal, 16)
                        .focused($isSearchFieldFocused)
                        .onChange(of: searchText) { _, newValue in
                            viewModel.performGlobalSearch(query: newValue)
                            places.update(newValue)
                            placeFailed = false
                        }
                        .submitLabel(.search)
                        .autocorrectionDisabled()
                        .accessibilityLabel("Campo de búsqueda")

                    if !searchText.isEmpty {
                        Button(action: { searchText = "" }) {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(.gray)
                        }
                        .padding(.trailing, 16)
                        .accessibilityLabel("Limpiar búsqueda")
                    }
                }
                .padding(.top, 16)

                List {
                    if !places.suggestions.isEmpty {
                        Section("Ver gasolineras cerca de…") {
                            ForEach(places.suggestions, id: \.self) { suggestion in
                                Button { choose(suggestion) } label: { SuggestionRow(suggestion: suggestion) }
                                    .disabled(isResolving)
                            }
                            if placeFailed {
                                Text("No se pudo localizar ese lugar. Inténtalo de nuevo.")
                                    .font(.caption)
                                    .foregroundStyle(.red)
                            }
                        }
                    }
                    if !viewModel.globalSearchResults.isEmpty {
                        Section("Gasolineras") {
                            ForEach(viewModel.globalSearchResults) { gasolinera in
                                NavigationLink(destination: GasolineraDetailView(gasolinera: gasolinera)) {
                                    GasolineraRow(gasolinera: gasolinera)
                                }
                            }
                        }
                    }
                }
                .listStyle(PlainListStyle())
            }
            .navigationTitle("Buscar")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Cerrar") { dismiss() }
                }
            }
            .onAppear {
                viewModel.performGlobalSearch(query: searchText)
                // Enfocar automáticamente el TextField cuando la vista aparece
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    self.isSearchFieldFocused = true
                }
            }
        }
    }

    private func choose(_ suggestion: MKLocalSearchCompletion) {
        isResolving = true
        Task {
            if let place = await places.resolve(suggestion) {
                viewModel.explore(place)
                dismiss()
            } else {
                placeFailed = true
            }
            isResolving = false
        }
    }
}
