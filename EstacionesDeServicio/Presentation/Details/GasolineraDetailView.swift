import SwiftUI
import MapKit

struct GasolineraDetailView: View {
    let gasolinera: Gasolinera
    /// El viaje desde el que se ha abierto la ficha, para poder añadirla como parada
    var trip: RouteModel?
    /// Combustible con el que se abre la ficha desde un viaje; sin él, el de la lista
    var fuelOverride: FuelType?
    private var currentFuel: FuelType { fuelOverride ?? viewModel.selectedFuelType }
    @EnvironmentObject var viewModel: GasolinerasViewModel
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var averages: [FuelType: Double] = [:]

    private var isFavorite: Bool { viewModel.favoriteIDs.contains(gasolinera.id) }

    /// El combustible elegido aparece primero
    private var fuels: [FuelType] {
        let available = FuelType.allCases.filter { gasolinera.price(for: $0) != nil }
        return available.filter { $0 == currentFuel } + available.filter { $0 != currentFuel }
    }

    var body: some View {
        List {
            Section {
                stationHeader

                if let trip {
                    TripStopRows(model: trip, station: gasolinera)
                    StationDirectionsButton(station: gasolinera, title: "Ir solo a esta gasolinera")
                        .buttonStyle(.borderless)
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

            Section("Ubicación") {
                Map(initialPosition: .region(MKCoordinateRegion(center: gasolinera.coordinate,
                                                                latitudinalMeters: 700, longitudinalMeters: 700)),
                    interactionModes: []) {
                    Annotation(gasolinera.rotulo, coordinate: gasolinera.coordinate) {
                        BrandBadge(brand: gasolinera.brand, size: 40, cornerRadius: 11)
                            .shadow(color: .black.opacity(0.3), radius: 3, y: 2)
                    }
                }
                .frame(height: 180)
                .listRowInsets(EdgeInsets())
            }

            let selectedFuel = currentFuel
            if gasolinera.price(for: selectedFuel) != nil,
               selectedFuel.productID != nil, gasolinera.municipioID != nil {
                PriceHistorySection(gasolinera: gasolinera, fuel: selectedFuel)
            }

            Section {
                let hours = gasolinera.horario.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty }
                if hours.isEmpty {
                    Text("Horario sin confirmar").foregroundStyle(.secondary)
                } else {
                    ForEach(Array(hours.enumerated()), id: \.offset) { _, segment in
                        Text(segment)
                    }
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
                    Label("Compartir gasolinera", systemImage: "square.and.arrow.up")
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
        // Las medias cambian al poner o quitar un descuento
        .onChange(of: viewModel.dataRevision) { averages = viewModel.averagesInRadius() }
    }

    private var stationHeader: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    BrandBadge(brand: gasolinera.brand, size: 36)
                    Text(gasolinera.rotulo)
                        .font(.title2.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                }
                Text(gasolinera.ubicacionCompleta)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) { stationStatus }
                    VStack(alignment: .leading, spacing: 4) { stationStatus }
                }
                .font(.subheadline)
            }

            Divider()
            let fuel = currentFuel
            if let price = gasolinera.price(for: fuel) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(fuel.displayName)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(Format.unitPrice(price, fuel: fuel))
                            .font(.title2.bold().monospacedDigit())
                        ListPriceText(list: gasolinera.listPrice(for: fuel), price: price)
                    }
                }
                .accessibilityElement(children: .combine)
            } else {
                Text("Sin precio de \(fuel.displayName)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            StationDiscountRow(station: gasolinera, fuel: fuel)

            if showsTankEstimate(for: fuel), let price = gasolinera.price(for: fuel) {
                Divider()
                keyFigures(fuel, price: price)
            }

            if let notice = viewModel.priceNotice {
                Label(notice, systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if trip == nil {
                HStack {
                    Spacer(minLength: 0)
                    StationDirectionsButton(station: gasolinera, title: "Cómo llegar")
                        .buttonStyle(.borderedProminent)
                        .buttonBorderShape(.capsule)
                        .controlSize(.regular)
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(.vertical, 6)
    }

    /// Lo que más se mira, de un vistazo
    private func keyFigures(_ fuel: FuelType, price: Double) -> some View {
        let liters = viewModel.fuelTankLiters
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        return layout {
            figure("Llenar \(Int(liters)) L", Format.euros(price * liters))
            if let average = averages[fuel] {
                let difference = (price - average) * liters
                figure("Frente a la media", "\(difference > 0 ? "+" : "−")\(Format.euros(abs(difference)))",
                       color: difference < -0.005 ? .accentColor : .primary)
            }
            if let distance = gasolinera.distancia {
                let cost = distance * RefuelCost.roadFactor / 1000 * viewModel.consumption / 100 * price
                figure("Llegar cuesta", "≈ \(Format.euros(cost))")
            }
        }
    }

    private func figure(_ title: String, _ value: String, color: Color = .primary) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var stationStatus: some View {
        if let distance = gasolinera.distancia {
            badge(Format.distance(distance), icon: "location.fill")
                .foregroundStyle(.secondary)
        }
        if let open = gasolinera.isOpen() {
            badge(open ? "Abierta ahora" : "Cerrada ahora", icon: "clock.fill")
                .foregroundStyle(open ? Color.accentColor : .red)
        }
    }

    private func badge(_ text: String, icon: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon).accessibilityHidden(true)
            Text(text)
        }
    }

    private var shareText: String {
        var text = "\(gasolinera.rotulo) · \(gasolinera.ubicacion)"
        if let price = gasolinera.listPrice(for: currentFuel) {
            text += "\n\(currentFuel.displayName): \(Format.price(price))"
        }
        return text + "\nhttps://maps.apple.com/?ll=\(gasolinera.coordinate.latitude),\(gasolinera.coordinate.longitude)"
    }

    private func priceRow(_ fuel: FuelType, price: Double) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))

        return layout {
            VStack(alignment: .leading, spacing: 4) {
                Label {
                    Text(fuel.displayName)
                        .font(.body.weight(fuel == currentFuel ? .semibold : .regular))
                } icon: {
                    MDIcon(name: fuel.iconName, size: 19)
                        .foregroundStyle(fuel.color)
                        .accessibilityHidden(true)
                }
                if let average = averages[fuel] {
                    Text(Format.difference(price - average, fuel: fuel))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
            VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 3) {
                Text(Format.unitPrice(price, fuel: fuel))
                    .font(.headline.monospacedDigit())
                ListPriceText(list: gasolinera.listPrice(for: fuel), price: price)
            }
            .layoutPriority(1)
        }
        .accessibilityElement(children: .combine)
    }

    private func showsTankEstimate(for fuel: FuelType) -> Bool {
        switch fuel {
        case .adblue, .gnc, .gnl, .hidrogeno: return false
        default: return true
        }
    }

}

struct StationDirectionsButton: View {
    let station: Gasolinera
    let title: String

    @AppStorage(SettingsKey.navigationApp) private var preferredApp = ""
    @State private var showsAppPicker = false
    @State private var remembersChoice = false

    var body: some View {
        Button {
            let installed = NavigationApp.installed
            if let app = installed.first(where: { $0.rawValue == preferredApp }) {
                app.open(station)
            } else if installed.count == 1, let app = installed.first {
                app.open(station)
            } else {
                remembersChoice = false
                showsAppPicker = true
            }
        } label: {
            Label(title, systemImage: "arrow.triangle.turn.up.right.diamond")
                .labelStyle(.titleAndIcon)
                .multilineTextAlignment(.center)
        }
        .sheet(isPresented: $showsAppPicker) {
            NavigationStack {
                Form {
                    Section {
                        ForEach(NavigationApp.installed) { app in
                            Button(app.rawValue) {
                                if remembersChoice { preferredApp = app.rawValue }
                                showsAppPicker = false
                                app.open(station)
                            }
                        }
                    }
                    Toggle("Recordar mi elección", isOn: $remembersChoice)
                }
                .navigationTitle("Cómo llegar")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancelar") { showsAppPicker = false }
                    }
                }
            }
        }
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
