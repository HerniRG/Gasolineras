import SwiftUI
import UserNotifications

/// Claves de los ajustes que se guardan fuera del modelo
enum SettingsKey {
    static let navigationApp = "navigationApp"
    static let routeOrder = "routeOrder"
    static let avoidTolls = "avoidTolls"
}

struct VehicleSettingsView: View {
    @EnvironmentObject var viewModel: GasolinerasViewModel

    var body: some View {
        Form {
            Section {
                Picker("Combustible habitual", selection: $viewModel.selectedFuelType) {
                    ForEach(FuelType.allCases) { Text($0.displayName).tag($0) }
                }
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
                    ForEach(SortOption.allCases) { Text($0.displayName).tag($0) }
                }
                Toggle("Mostrar solo las abiertas", isOn: $viewModel.onlyOpen)
            } footer: {
                Text("El coste con desvío incluye el llenado y el combustible que gastarías para ir a la gasolinera.")
            }
        }
        .navigationTitle("Búsqueda")
    }
}

struct RouteSettingsView: View {
    @AppStorage(SettingsKey.routeOrder) private var order = RouteOrder.cost
    @AppStorage(SettingsKey.navigationApp) private var navigationApp = ""
    @AppStorage(SettingsKey.avoidTolls) private var avoidTolls = false

    var body: some View {
        Form {
            Section("Gasolineras en ruta") {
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
                    Text("Elegir al navegar").tag("")
                    ForEach(NavigationApp.installed) { Text($0.rawValue).tag($0.rawValue) }
                }
            } header: {
                Text("Navegación")
            } footer: {
                Text("Si solo tienes un navegador disponible, se abre directamente al tocar «Cómo llegar».")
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
                    GasolineraRow(gasolinera: station)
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
    @State private var testResult: Bool?
    @State private var isSendingTest = false
    @State private var isChangingPermission = false

    var body: some View {
        Form {
            Section {
                Toggle("Avisar si baja una favorita", isOn: Binding(get: { enabled && !denied }, set: setEnabled))
                    .disabled(isChangingPermission || denied)
                if isChangingPermission { ProgressView("Comprobando permiso…") }
                if denied {
                    Button("Permite las notificaciones en Ajustes") { viewModel.openSettings() }
                }
            } footer: {
                Text(viewModel.favoriteIDs.isEmpty
                     ? "Guarda alguna gasolinera como favorita para recibir avisos."
                     : "\(viewModel.favoriteIDs.count == 1 ? "Se vigila tu favorita" : "Se vigilan tus \(viewModel.favoriteIDs.count) favoritas") con \(viewModel.selectedFuelType.displayName). Se comprueba al abrir la app, en segundo plano y al actualizarse sus widgets.")
            }

            if enabled && !denied {
                AlertStatusSection()

                Section {
                    Picker("Bajada mínima", selection: $threshold) {
                        Text("Cualquier bajada").tag(PriceDrop.defaultThreshold)
                        Text("1 céntimo").tag(0.01)
                        Text("2 céntimos").tag(0.02)
                        Text("5 céntimos").tag(0.05)
                    }
                    Button("Enviar un aviso de prueba") {
                        isSendingTest = true
                        testResult = nil
                        Task {
                            testResult = await PriceAlerts.sendTest()
                            isSendingTest = false
                        }
                    }
                    .disabled(isSendingTest)
                    if isSendingTest {
                        ProgressView("Enviando aviso…")
                    } else if let testResult {
                        Label(testResult ? "Aviso de prueba enviado" : "No se pudo enviar el aviso",
                              systemImage: testResult ? "checkmark.circle" : "exclamationmark.triangle")
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle("Avisos de bajada")
        .onChange(of: threshold) { PriceAlerts.sync() }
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
        isChangingPermission = true
        Task {
            _ = await PriceAlerts.enable()
            let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
            denied = status == .denied
            isChangingPermission = false
        }
    }
}

/// Para saber si iOS está dejando comprobar los precios
private struct AlertStatusSection: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var lastCheck: Date?
    @State private var isChecking = false

    var body: some View {
        Section {
            LabeledContent("Última comprobación",
                           value: lastCheck?.formatted(date: .abbreviated, time: .shortened) ?? "Todavía ninguna")
            Button {
                isChecking = true
                Task {
                    await PriceWatch.check()
                    lastCheck = PriceWatch.load().lastCheck
                    isChecking = false
                }
            } label: {
                if isChecking { ProgressView("Comprobando…") } else { Text("Comprobar ahora") }
            }
            .disabled(isChecking)
            if UIApplication.shared.backgroundRefreshStatus != .available {
                Label("La actualización en segundo plano está desactivada. Actívala en Ajustes del iPhone.",
                      systemImage: "exclamationmark.triangle")
            }
            if ProcessInfo.processInfo.isLowPowerModeEnabled {
                Label("Con el modo de bajo consumo, iOS no comprueba en segundo plano.", systemImage: "battery.25")
            }
        } footer: {
            Text("Para que lleguen antes: añade un widget de Tu Gasolinera y no cierres la app deslizándola hacia arriba. iOS decide el momento de cada comprobación.")
        }
        .task(id: scenePhase) { lastCheck = PriceWatch.load().lastCheck }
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
