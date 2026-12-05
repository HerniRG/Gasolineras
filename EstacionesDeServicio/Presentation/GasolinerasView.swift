import SwiftUI

struct GasolinerasView: View {
    @EnvironmentObject var viewModel: GasolinerasViewModel
    @State private var selectedTab: Tab = .list
    @State private var isShowingPreferences = false
    @State private var isNavigatingToSearch = false

    enum Tab { case list, map }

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
                        .accessibilityLabel("Preferencias")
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
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                FilterControlsView(showsListOptions: selectedTab == .list)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Picker("Vista", selection: $selectedTab.animation(.easeInOut(duration: 0.25))) {
                    Label("Lista", systemImage: "list.bullet").tag(Tab.list)
                    Label("Mapa", systemImage: "map").tag(Tab.map)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 60)
                .padding(.vertical, 8)
                .background(.bar)
            }
            .sensoryFeedback(.selection, trigger: selectedTab)
        }
    }
}
