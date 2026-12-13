import SwiftUI
import StoreKit

struct GasolinerasView: View {
    @EnvironmentObject var viewModel: GasolinerasViewModel
    @Environment(\.requestReview) private var requestReview
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("reviewFirstListUse") private var reviewFirstListUse = 0.0
    @AppStorage("reviewLastRequest") private var reviewLastRequest = 0.0
    @State private var reviewCandidate: String?
    @State private var selectedTab: AppSection = .list
    @State private var isShowingPreferences = false
    @Binding var isNavigatingToSearch: Bool
    @StateObject private var routeModel = RouteModel(defaults: .standard)

    enum AppSection { case list, map, route }

    var body: some View {
        content
            .task(id: reviewCandidate) { await requestReviewAfterSavingFavorite() }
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

    private var content: some View {
        TabView(selection: $selectedTab) {
            screen {
                stationContent {
                    GasolinerasListView(onFavoriteSaved: { reviewCandidate = $0 },
                                        onSearch: { isNavigatingToSearch = true })
                        .onAppear {
                            if reviewFirstListUse == 0 {
                                reviewFirstListUse = Date().timeIntervalSince1970
                            }
                        }
                } loading: {
                    SkeletonLoadingView()
                }
                .safeAreaInset(edge: .top, spacing: 0) { FilterControlsView(showsListOptions: true) }
            }
            .tabItem { Label("Lista", systemImage: "list.bullet") }
            .tag(AppSection.list)

            screen {
                stationContent {
                    MapaGasolinerasView()
                } loading: {
                    ProgressView("Cargando el mapa…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .safeAreaInset(edge: .top, spacing: 0) { FilterControlsView(showsListOptions: false) }
            }
            .tabItem { Label("Mapa", systemImage: "map") }
            .tag(AppSection.map)

            screen {
                stationContent {
                    RouteView(model: routeModel)
                } loading: {
                    ProgressView("Cargando gasolineras…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .tabItem { Label("Ruta", systemImage: "point.topleft.down.to.point.bottomright.curvepath") }
            .tag(AppSection.route)
        }
        .sensoryFeedback(.selection, trigger: selectedTab)
    }

    @ViewBuilder
    private func stationContent<Ready: View, Loading: View>(
        @ViewBuilder _ ready: () -> Ready, @ViewBuilder loading: () -> Loading
    ) -> some View {
        if viewModel.isLoading {
            loading()
        } else if let error = viewModel.errorMessage {
            ErrorView(error: error, retryAction: viewModel.retryLoading)
        } else {
            ready()
        }
    }

    private func requestReviewAfterSavingFavorite() async {
        guard let stationID = reviewCandidate else { return }
        defer { if reviewCandidate == stationID { reviewCandidate = nil } }

        let day: TimeInterval = 24 * 60 * 60
        let now = Date().timeIntervalSince1970
        guard reviewFirstListUse > 0, now - reviewFirstListUse >= 7 * day,
              reviewLastRequest == 0 || now - reviewLastRequest >= 120 * day else { return }

        // Deja que termine la animación al guardar y comprueba que la lista sigue visible.
        do {
            try await Task.sleep(for: .seconds(1))
        } catch {
            return
        }
        guard !Task.isCancelled, scenePhase == .active, selectedTab == .list,
              !isShowingPreferences, !isNavigatingToSearch, viewModel.linkedStation == nil,
              viewModel.favoriteIDs.contains(stationID) else { return }

        reviewLastRequest = Date().timeIntervalSince1970
        requestReview()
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
                                .accessibilityHidden(true)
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
