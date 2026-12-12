import SwiftUI
import MapKit

struct GasolineraDetailView: View {
    let gasolinera: Gasolinera
    /// El viaje desde el que se ha abierto la ficha, para poder añadirla como parada
    var trip: RouteModel?
    @EnvironmentObject var viewModel: GasolinerasViewModel

    @State private var isShowingNavigationOptions = false
    @AppStorage(SettingsKey.navigationApp) private var preferredApp = ""
    @State private var averages: [FuelType: Double] = [:]

    private var isFavorite: Bool { viewModel.favoriteIDs.contains(gasolinera.id) }

    /// El combustible elegido aparece primero
    private var fuels: [FuelType] {
        let available = FuelType.allCases.filter { gasolinera.price(for: $0) != nil }
        return available.filter { $0 == viewModel.selectedFuelType } + available.filter { $0 != viewModel.selectedFuelType }
    }

    var body: some View {
        List {
            Section {
                Map(initialPosition: .region(MKCoordinateRegion(center: gasolinera.coordinate,
                                                                latitudinalMeters: 700, longitudinalMeters: 700)),
                    interactionModes: []) {
                    if let brand = gasolinera.brand {
                        Annotation(gasolinera.rotulo, coordinate: gasolinera.coordinate) {
                            BrandBadge(brand: brand, size: 40, cornerRadius: 11)
                                .shadow(color: .black.opacity(0.3), radius: 3, y: 2)
                        }
                    } else {
                        Marker(gasolinera.rotulo, systemImage: "fuelpump.fill", coordinate: gasolinera.coordinate)
                            .tint(Color.accentColor)
                    }
                }
                .frame(height: 180)
                .listRowInsets(EdgeInsets())

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 10) {
                        if let brand = gasolinera.brand { BrandBadge(brand: brand, size: 44) }
                        Text(gasolinera.rotulo)
                            .font(.title.bold())
                    }
                    Text(gasolinera.ubicacionCompleta)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                    HStack(spacing: 12) {
                        if let distance = gasolinera.distancia {
                            badge(Format.distance(distance), icon: "location.fill")
                                .foregroundStyle(.secondary)
                        }
                        if let open = gasolinera.isOpen() {
                            badge(open ? "Abierta ahora" : "Cerrada ahora", icon: "clock.fill")
                                .foregroundStyle(open ? Color.accentColor : .red)
                        }
                    }
                    .font(.subheadline.weight(.medium))
                }
                .padding(.vertical, 4)

                if let trip {
                    TripStopRows(model: trip, station: gasolinera)
                    Button("Ir solo a esta gasolinera", action: directions)
                        .font(.subheadline)
                } else {
                    Button(action: directions) {
                        badge("Cómo llegar", icon: "arrow.triangle.turn.up.right.diamond.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }
            }

            Section {
                ForEach(fuels) { fuel in
                    if let price = gasolinera.price(for: fuel) {
                        priceRow(fuel, price: price)
                    }
                }
            } header: {
                Text("Precios")
            } footer: {
                Text("Depósito de \(Int(viewModel.fuelTankLiters)) litros. Medias en un radio de \(Int(viewModel.radius)) km.")
            }

            if let distance = gasolinera.distancia, let total = viewModel.realCost(of: gasolinera) {
                Section {
                    LabeledContent("Llenado con desvío", value: "≈ \(Format.euros(total))")
                } footer: {
                    Text("Estimación con ida y vuelta de \(Format.distance(distance * RefuelCost.roadFactor)) por trayecto y un consumo de \(viewModel.consumption.formatted()) L/100 km.")
                }
            }

            if let fuel = fuels.first, fuel.productID != nil, gasolinera.municipioID != nil {
                PriceHistorySection(gasolinera: gasolinera, fuel: fuel)
            }

            Section {
                ForEach(Array(gasolinera.horario.split(separator: ";").enumerated()), id: \.offset) { _, segment in
                    Text(segment.trimmingCharacters(in: .whitespaces))
                }
            } header: {
                Text("Horario")
            } footer: {
                Text("Horario habitual publicado; puede variar en festivos.")
            }
        }
        .navigationTitle("Detalles")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                ShareLink(item: shareText) {
                    Image(systemName: "square.and.arrow.up")
                }
                Button { viewModel.toggleFavorite(gasolinera) } label: {
                    Image(systemName: isFavorite ? "heart.fill" : "heart")
                        .foregroundStyle(.pink)
                }
                .accessibilityLabel(isFavorite ? "Quitar de favoritas" : "Añadir a favoritas")
            }
        }
        .sensoryFeedback(.selection, trigger: isFavorite)
        .onAppear { averages = viewModel.averagesInRadius() }
        .confirmationDialog("Cómo llegar", isPresented: $isShowingNavigationOptions, titleVisibility: .visible) {
            ForEach(NavigationApp.installed) { app in
                Button(app.rawValue) { app.open(gasolinera) }
            }
            Button("Cancelar", role: .cancel) { }
        }
    }

    private func directions() {
        if let app = NavigationApp.installed.first(where: { $0.rawValue == preferredApp }) {
            app.open(gasolinera)
        } else {
            isShowingNavigationOptions = true
        }
    }

    private func badge(_ text: String, icon: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
            Text(text)
        }
    }

    private var shareText: String {
        var text = "\(gasolinera.rotulo) · \(gasolinera.ubicacion)"
        if let price = gasolinera.price(for: viewModel.selectedFuelType) {
            text += "\n\(viewModel.selectedFuelType.displayName): \(Format.price(price))"
        }
        return text + "\nhttps://maps.apple.com/?ll=\(gasolinera.coordinate.latitude),\(gasolinera.coordinate.longitude)"
    }

    private func priceRow(_ fuel: FuelType, price: Double) -> some View {
        HStack(spacing: 12) {
            MDIcon(name: fuel.iconName, size: 26)
                .foregroundStyle(fuel.color)
            VStack(alignment: .leading, spacing: 2) {
                Text(fuel.displayName)
                    .fontWeight(fuel == viewModel.selectedFuelType ? .bold : .regular)
                if let average = averages[fuel] {
                    Text(Format.difference(price - average))
                        .font(.caption)
                        .foregroundStyle(price <= average ? Color.accentColor : .red)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(Format.price(price))
                    .font(.title3.bold().monospacedDigit())
                Text(Format.euros(price * viewModel.fuelTankLiters))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Acciones de la ficha cuando se abre desde una ruta
private struct TripStopRows: View {
    @ViewBuilder
    private func detourLine(_ stop: RouteStop) -> some View {
        if let detour = model.detours[stop.id] {
            Label(detour.isOnRoute ? "Está en tu camino" : "Hay que salir de la ruta: añade \(Format.distance(detour.extraMeters))",
                  systemImage: "arrow.triangle.branch")
                .font(.subheadline).foregroundStyle(detour.isOnRoute ? Color.secondary : Color.orange)
        } else {
            Label(checked ? "No se ha podido comprobar si hay que salir de la ruta" : "Comprobando si hay que salir de la ruta…",
                  systemImage: "arrow.triangle.branch")
                .font(.subheadline).foregroundStyle(.secondary)
        }
    }

    /// Ya se intentó comprobar
    @State private var checked = false
    @ObservedObject var model: RouteModel
    let station: Gasolinera
    @AppStorage(SettingsKey.avoidTolls) private var avoidTolls = false
    @EnvironmentObject var viewModel: GasolinerasViewModel

    var body: some View {
        if let stop = model.stops.first(where: { $0.id == station.id }),
           let reach = model.reach(to: stop.along, liters: viewModel.fuelTankLiters, consumption: viewModel.consumption),
           reach.status(at: stop.along) != .fine {
            VStack(alignment: .leading, spacing: 4) {
                FuelReachLabel(status: reach.status(at: stop.along))
                Text("Está en el km \(Int(stop.along / 1000)) y el depósito te da hasta el \(Int(reach.limit / 1000)). Añade antes una parada.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        if let stop = model.stops.first(where: { $0.id == station.id }) {
            detourLine(stop)
        }
        StopToggleButton(model: model, station: station)
            // Si aún no se conocía el desvío real, se calcula al abrir la ficha
            .task {
                guard let stop = model.stops.first(where: { $0.id == station.id }) else { return }
                // También las que habría que usar para llegar hasta ella
                let refuels = model.refuels(before: stop, liters: viewModel.fuelTankLiters, consumption: viewModel.consumption)
                for refuel in refuels { await model.ensureDetour(refuel) }
                // Si Apple pide esperar, se reintenta
                var attempts = 0
                while await !model.ensureDetour(stop), attempts < 4, !Task.isCancelled {
                    attempts += 1
                    try? await Task.sleep(for: .seconds(20))
                }
                checked = true
            }
        if let stop = model.stops.first(where: { $0.id == station.id }) {
            StopNavigation.Toward(model: model, stop: stop)
        } else if let destination = model.destination {
            StopNavigationButton(stations: [station], origin: model.origin?.coordinate,
                                 destination: destination.coordinate, avoidTolls: avoidTolls)
        }
    }
}

enum NavigationApp: String, CaseIterable, Identifiable {
    case appleMaps = "Apple Maps"
    case googleMaps = "Google Maps"
    case waze = "Waze"

    var id: String { rawValue }

    private var scheme: String? {
        switch self {
        case .appleMaps: return nil
        case .googleMaps: return "comgooglemaps://"
        case .waze: return "waze://"
        }
    }

    @MainActor static var installed: [NavigationApp] {
        allCases.filter { app in
            guard let scheme = app.scheme, let url = URL(string: scheme) else { return true }
            return UIApplication.shared.canOpenURL(url)
        }
    }

    /// Enlace para ir en coche a un punto con esta aplicación
    func directionsURL(to c: CLLocationCoordinate2D) -> URL? {
        switch self {
        case .appleMaps: return URL(string: "https://maps.apple.com/?daddr=\(c.latitude),\(c.longitude)&dirflg=d")
        case .googleMaps: return URL(string: "comgooglemaps://?daddr=\(c.latitude),\(c.longitude)&directionsmode=driving")
        case .waze: return URL(string: "waze://?ll=\(c.latitude),\(c.longitude)&navigate=yes")
        }
    }

    @MainActor func open(_ station: Gasolinera) {
        let c = station.coordinate
        let link: String
        switch self {
        case .appleMaps:
            if #available(iOS 18.4, *), UserDefaults.standard.bool(forKey: SettingsKey.avoidTolls),
               let url = URL(string: "https://maps.apple.com/directions?destination=\(c.latitude),\(c.longitude)&mode=driving&avoid=tolls") {
                UIApplication.shared.open(url)
                return
            }
            let item = MKMapItem(placemark: MKPlacemark(coordinate: c))
            item.name = station.rotulo
            item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving])
            return
        case .googleMaps: link = "comgooglemaps://?daddr=\(c.latitude),\(c.longitude)&directionsmode=driving"
        case .waze: link = "waze://?ll=\(c.latitude),\(c.longitude)&navigate=yes"
        }
        if let url = URL(string: link) { UIApplication.shared.open(url) }
    }
}
