import SwiftUI
import UserNotifications

/// Claves de los ajustes que se guardan fuera del modelo
enum SettingsKey {
    static let navigationApp = "navigationApp"
    static let routeOffset = "routeOffset"
    static let routeOrder = "routeOrder"
    static let avoidTolls = "avoidTolls"
}

struct VehicleSettingsView: View {
    @EnvironmentObject var viewModel: GasolinerasViewModel

    var body: some View {
        Form {
            Section("Combustible habitual") {
                FuelSelectionGrid(selectedFuelType: $viewModel.selectedFuelType)
                    .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
            }

            Section {
                VehicleDataView(liters: $viewModel.fuelTankLiters, consumption: $viewModel.consumption)
                    .padding(.vertical, 6)
                LabeledContent("Autonomía aproximada",
                               value: "\(Int(viewModel.fuelTankLiters / viewModel.consumption * 100)) km")
            } header: {
                Text("Tu vehículo")
            } footer: {
                Text("Se usan para calcular el coste de llenado y el coste real con desvío, también en la ruta.")
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Mi vehículo")
    }
}

struct SearchSettingsView: View {
    @EnvironmentObject var viewModel: GasolinerasViewModel

    var body: some View {
        Form {
            Section {
                Picker("Radio de búsqueda", selection: $viewModel.radius) {
                    ForEach(FilterControlsView.radiusOptions, id: \.self) { Text("\(Int($0)) km").tag($0) }
                }
                Picker("Ordenar la lista por", selection: $viewModel.sortOption) {
                    ForEach(SortOption.allCases) { Text($0.rawValue).tag($0) }
                }
                Toggle("Mostrar solo las abiertas", isOn: $viewModel.onlyOpen)
            } footer: {
                Text("«Coste real» suma al llenado del depósito lo que cuesta desviarte hasta la gasolinera.")
            }
        }
        .navigationTitle("Búsqueda")
    }
}

struct RouteSettingsView: View {
    @AppStorage(SettingsKey.routeOffset) private var offset = 2000.0
    @AppStorage(SettingsKey.routeOrder) private var order = RouteOrder.cost
    @AppStorage(SettingsKey.navigationApp) private var navigationApp = ""
    @AppStorage(SettingsKey.avoidTolls) private var avoidTolls = false

    var body: some View {
        Form {
            Section("Gasolineras en ruta") {
                Picker("Desvío máximo", selection: $offset) {
                    Text("500 m").tag(500.0)
                    Text("2 km").tag(2000.0)
                    Text("5 km").tag(5000.0)
                }
                Picker("Orden", selection: $order) {
                    ForEach(RouteOrder.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
            }

            Section {
                Toggle("Evitar peajes", isOn: $avoidTolls)
            } footer: {
                Text("Se aplica al calcular rutas y al abrir Apple Maps. Google Maps y Waze usan sus propios ajustes.")
            }

            Section {
                Picker("Cómo llegar con", selection: $navigationApp) {
                    Text("Preguntar siempre").tag("")
                    ForEach(NavigationApp.installed) { Text($0.rawValue).tag($0.rawValue) }
                }
            } header: {
                Text("Navegación")
            } footer: {
                Text("Solo aparecen las aplicaciones instaladas en tu iPhone.")
            }
        }
        .navigationTitle("Ruta y navegación")
    }
}

struct FavoritesSettingsView: View {
    @EnvironmentObject var viewModel: GasolinerasViewModel

    var body: some View {
        List {
            ForEach(viewModel.favoriteStations) { station in
                NavigationLink(destination: GasolineraDetailView(gasolinera: station)) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(station.rotulo)
                            Text("\(station.direccion), \(station.localidad)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                        Spacer()
                        Text(station.price(for: viewModel.selectedFuelType).map(Format.price) ?? "—")
                            .fontWeight(.semibold)
                            .monospacedDigit()
                    }
                }
                .swipeActions {
                    Button("Quitar", role: .destructive) { viewModel.toggleFavorite(station) }
                }
            }
        }
        .overlay {
            if viewModel.favoriteStations.isEmpty {
                ContentUnavailableView("Sin favoritas", systemImage: "heart",
                                       description: Text("Desliza una gasolinera en la lista o pulsa el corazón en su ficha."))
            }
        }
        .navigationTitle("Favoritas")
    }
}

struct AlertSettingsView: View {
    @EnvironmentObject var viewModel: GasolinerasViewModel
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(PriceAlerts.enabledKey) private var enabled = false
    @AppStorage(PriceDrop.thresholdKey) private var threshold = PriceDrop.defaultThreshold
    @State private var denied = false
    @State private var testSent = false

    var body: some View {
        Form {
            Section {
                Toggle("Avisar si baja una favorita", isOn: Binding(get: { enabled }, set: setEnabled))
                if denied {
                    Button("Permite las notificaciones en Ajustes") { viewModel.openSettings() }
                }
            } footer: {
                Text(viewModel.favoriteIDs.isEmpty
                     ? "Guarda alguna gasolinera como favorita para recibir avisos."
                     : "Se vigilan tus \(viewModel.favoriteIDs.count) favoritas con \(viewModel.selectedFuelType.displayName). iOS decide cuándo comprobar los precios, así que el aviso puede tardar horas.")
            }

            if enabled {
                Section {
                    Picker("Bajada mínima", selection: $threshold) {
                        Text("Cualquier bajada").tag(PriceDrop.defaultThreshold)
                        Text("1 céntimo").tag(0.01)
                        Text("2 céntimos").tag(0.02)
                        Text("5 céntimos").tag(0.05)
                    }
                    Button(testSent ? "Aviso de prueba enviado" : "Enviar un aviso de prueba") {
                        Task {
                            await PriceAlerts.sendTest()
                            testSent = true
                        }
                    }
                }
            }
        }
        .navigationTitle("Avisos de bajada")
        .task(id: scenePhase) {
            // El permiso puede haberse cambiado en los Ajustes del iPhone
            let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
            denied = status == .denied
        }
    }

    private func setEnabled(_ value: Bool) {
        guard value else {
            PriceAlerts.disable()
            return
        }
        Task { denied = await !PriceAlerts.enable() }
    }
}

struct WidgetSiriView: View {
    var body: some View {
        Form {
            Section("Widget en la pantalla de inicio") {
                step(1, "Mantén pulsada la pantalla de inicio hasta que se muevan los iconos.")
                step(2, "Toca «Editar» y después «Añadir widget».")
                step(3, "Busca «Tu Gasolinera» y elige «Más barata cerca» o «Mis favoritas».")
            }
            Section {
                Text("Mantén pulsada la pantalla de bloqueo, toca «Personalizar» y añade el widget rectangular.")
            } header: {
                Text("Widget en la pantalla de bloqueo")
            } footer: {
                Text("El widget usa tu combustible, tu radio de búsqueda y tu última ubicación.")
            }
            Section {
                Text("«Gasolinera más barata en Tu Gasolinera»")
                Text("«Dónde repostar con Tu Gasolinera»")
                Link(destination: URL(string: "shortcuts://")!) {
                    Label("Abrir la app Atajos", systemImage: "square.2.layers.3d")
                }
            } header: {
                Text("Pregúntale a Siri")
            }
        }
        .navigationTitle("Widget y Siri")
    }

    private func step(_ number: Int, _ text: String) -> some View {
        Label(text, systemImage: "\(number).circle.fill")
    }
}
