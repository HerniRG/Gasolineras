import SwiftUI

struct PreferencesView: View {
    @EnvironmentObject var viewModel: GasolinerasViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var showsWhatsNew = false
    @State private var confirmsWelcome = false
    @AppStorage("onboardingCompleted") private var onboardingCompleted = false
    @AppStorage(PriceAlerts.enabledKey) private var alertsEnabled = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Preferencias") {
                    link("Mi vehículo", icon: "car.fill", color: .blue,
                         value: viewModel.selectedFuelType.displayName) { VehicleSettingsView() }
                    link("Búsqueda", icon: "scope", color: .indigo,
                         value: "\(Int(viewModel.radius)) km") { SearchSettingsView() }
                    link("Mis descuentos", icon: "percent", color: .green,
                         value: "\(viewModel.discounts.filter(\.isActive).count)") { DiscountsView() }
                    link("Ruta y navegación", icon: "point.topleft.down.to.point.bottomright.curvepath", color: .teal) { RouteSettingsView() }
                }

                Section("Favoritas y avisos") {
                    link("Favoritas", icon: "heart.fill", color: .pink,
                         value: "\(viewModel.favoriteIDs.count)") { FavoritesSettingsView() }
                    link("Avisos de bajada", icon: "bell.fill", color: .orange,
                         value: alertsEnabled ? "Sí" : "No") { AlertSettingsView() }
                    link("Widget y Siri", icon: "square.grid.2x2.fill", color: .purple) { WidgetSiriView() }
                }

                Section("Datos") {
                    if let updated = viewModel.lastUpdated {
                        LabeledContent("Última actualización", value: updated.formatted(date: .abbreviated,
                                                                                  time: Calendar.current.isDateInToday(updated) ? .shortened : .omitted))
                    }
                    Button {
                        Task { await viewModel.refresh() }
                    } label: {
                        if viewModel.isRefreshing {
                            ProgressView("Actualizando precios…")
                        } else {
                            Label("Actualizar precios", systemImage: "arrow.clockwise")
                        }
                    }
                        .disabled(viewModel.isRefreshing)
                    if viewModel.sourceEmpty {
                        Text("El Ministerio no está publicando precios ahora mismo. Se muestran los últimos disponibles.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Text("Fuente: Ministerio para la Transición Ecológica y el Reto Demográfico.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("Ayuda") {
                    Button(action: openAppStoreReview) {
                        Label("Valorar Tu Gasolinera", systemImage: "star")
                    }
                    Button("Ver las novedades") { showsWhatsNew = true }
                    Button("Repetir la bienvenida") { confirmsWelcome = true }
                    Button("Permisos de la app en Ajustes del iPhone") { viewModel.openSettings() }
                    LabeledContent("Versión", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "-")
                    Text("Iconos: Material Design Icons (Pictogrammers), licencia Apache 2.0.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Ajustes")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Cerrar") { dismiss() }
                }
            }
            .sheet(isPresented: $showsWhatsNew) { WhatsNewView() }
            .confirmationDialog("¿Repetir la bienvenida?", isPresented: $confirmsWelcome, titleVisibility: .visible) {
                Button("Repetir") { onboardingCompleted = false }
                Button("Cancelar", role: .cancel) { }
            } message: {
                Text("Tus favoritas y ajustes se conservan.")
            }
        }
    }

    private func openAppStoreReview() {
        guard let productPage = URL(string: "https://apps.apple.com/es/app/tu-gasolinera/id6740055324") else { return }
        #if targetEnvironment(simulator)
        openURL(productPage)
        #else
        guard let reviewURL = URL(string: "itms-apps://apps.apple.com/app/id6740055324?action=write-review") else { return }
        openURL(reviewURL) { accepted in
            if !accepted { openURL(productPage) }
        }
        #endif
    }

    private func link<Destination: View>(_ title: String, icon: String, color: Color, value: String = "",
                                         @ViewBuilder destination: () -> Destination) -> some View {
        NavigationLink(destination: destination()) {
            LabeledContent {
                if !value.isEmpty { Text(value) }
            } label: {
                Label {
                    Text(title)
                } icon: {
                    Image(systemName: icon).foregroundStyle(color)
                }
            }
        }
    }
}

#Preview {
    PreferencesView()
        .environmentObject(GasolinerasViewModel())
}
