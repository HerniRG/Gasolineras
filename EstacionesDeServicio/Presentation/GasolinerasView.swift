import SwiftUI

struct GasolinerasView: View {
    @EnvironmentObject var viewModel: GasolinerasViewModel
    @State private var selectedTab: Tab = .list
    @State private var isShowingPreferences = false
    @State private var isNavigatingToSearch = false
    @StateObject private var routeModel = RouteModel()

    enum Tab { case list, map, route }

    var body: some View {
        NavigationStack {
            content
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
            SkeletonLoadingView()
        } else if let error = viewModel.errorMessage {
            ErrorView(error: error, retryAction: viewModel.retryLoading)
        } else {
            Group {
                switch selectedTab {
                case .list: GasolinerasListView()
                case .map: MapaGasolinerasView()
                case .route: RouteView(model: routeModel)
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                if selectedTab != .route {
                    FilterControlsView(showsListOptions: selectedTab == .list)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Picker("Vista", selection: $selectedTab.animation(.easeInOut(duration: 0.25))) {
                    Label("Lista", systemImage: "list.bullet").tag(Tab.list)
                    Label("Mapa", systemImage: "map").tag(Tab.map)
                    Label("Ruta", systemImage: "point.topleft.down.to.point.bottomright.curvepath").tag(Tab.route)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 40)
                .padding(.vertical, 8)
                .background(.bar)
            }
            .sensoryFeedback(.selection, trigger: selectedTab)
        }
    }
}
