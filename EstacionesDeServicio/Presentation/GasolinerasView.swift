import SwiftUI

struct GasolinerasView: View {
    @EnvironmentObject var viewModel: GasolinerasViewModel
    @State private var selectedTab: AppSection = .list
    @State private var isShowingPreferences = false
    @State private var isNavigatingToSearch = false
    @StateObject private var routeModel = RouteModel(defaults: .standard)

    enum AppSection { case list, map, route }

    var body: some View {
        content
            .sheet(isPresented: $isShowingPreferences) {
                PreferencesView()
                    .environmentObject(viewModel)
            }
            .fullScreenCover(isPresented: $isNavigatingToSearch) {
                SearchView()
                    .environmentObject(viewModel)
            }
            .sheet(item: $viewModel.linkedStation) { station in
                NavigationStack {
                    GasolineraDetailView(gasolinera: station)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Cerrar") { viewModel.linkedStation = nil }
                            }
                        }
                }
                .environmentObject(viewModel)
            }
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.isLoading {
            screen { SkeletonLoadingView() }
        } else if let error = viewModel.errorMessage {
            screen { ErrorView(error: error, retryAction: viewModel.retryLoading) }
        } else {
            TabView(selection: $selectedTab) {
                screen {
                    GasolinerasListView()
                        .safeAreaInset(edge: .top, spacing: 0) { FilterControlsView(showsListOptions: true) }
                }
                .tabItem { Label("Lista", systemImage: "list.bullet") }
                .tag(AppSection.list)

                screen {
                    MapaGasolinerasView()
                        .safeAreaInset(edge: .top, spacing: 0) { FilterControlsView(showsListOptions: false) }
                }
                .tabItem { Label("Mapa", systemImage: "map") }
                .tag(AppSection.map)

                screen { RouteView(model: routeModel) }
                    .tabItem { Label("Ruta", systemImage: "point.topleft.down.to.point.bottomright.curvepath") }
                    .tag(AppSection.route)
            }
            .sensoryFeedback(.selection, trigger: selectedTab)
        }
    }

    /// Cada pestaña navega por su cuenta y comparte la cabecera
    private func screen<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        NavigationStack {
            content()
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .principal) {
                        HStack(spacing: 8) {
                            Image("gasolineraIcon")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 28, height: 28)
                            Text("Tu Gasolinera")
                                .font(.headline)
                        }
                    }
                    ToolbarItem(placement: .topBarLeading) {
                        Button { isNavigatingToSearch = true } label: {
                            Image(systemName: "magnifyingglass")
                        }
                        .accessibilityLabel("Buscar gasolineras")
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { isShowingPreferences = true } label: {
                            Image(systemName: "gearshape.fill")
                        }
                        .accessibilityLabel("Ajustes")
                    }
                }
        }
    }
}
