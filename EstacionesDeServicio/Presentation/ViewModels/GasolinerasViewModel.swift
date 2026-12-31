import Foundation
import SwiftUI
import MapKit
import WidgetKit

@MainActor
final class GasolinerasViewModel: NSObject, ObservableObject, @preconcurrency CLLocationManagerDelegate {
    // MARK: - Preferencias
    @Published var selectedFuelType: FuelType {
        didSet {
            UserDefaults.standard.set(selectedFuelType.rawValue, forKey: "selectedFuelTypeRaw")
            updateFilteredGasolineras()
        }
    }

    @Published var fuelTankLiters: Double {
        didSet {
            UserDefaults.standard.set(fuelTankLiters, forKey: "fuelTankLiters")
            updateFilteredGasolineras()
        }
    }

    @Published var sortOption: SortOption {
        didSet {
            UserDefaults.standard.set(sortOption.rawValue, forKey: "sortOption")
            updateFilteredGasolineras()
        }
    }

    /// Radio de búsqueda en kilómetros
    @Published var radius: Double {
        didSet {
            UserDefaults.standard.set(radius, forKey: "searchRadius")
            updateFilteredGasolineras()
        }
    }

    /// Consumo del coche en litros cada 100 km
    @Published var consumption: Double {
        didSet {
            UserDefaults.standard.set(consumption, forKey: "consumption")
            updateFilteredGasolineras()
        }
    }

    @Published var onlyOpen: Bool {
        didSet {
            UserDefaults.standard.set(onlyOpen, forKey: "onlyOpen")
            updateFilteredGasolineras()
        }
    }

    /// Cadenas que se quieren ver; vacío, todas
    @Published var networkFilter: Set<String> {
        didSet {
            UserDefaults.standard.set(Array(networkFilter), forKey: "networkFilter")
            updateFilteredGasolineras()
        }
    }

    @Published private(set) var discounts: [Discount] = DiscountBook.shared.all

    @Published var showOnlyFavorites = false {
        didSet { updateFilteredGasolineras() }
    }

    @Published private(set) var favoriteIDs: Set<String> {
        didSet { UserDefaults.standard.set(Array(favoriteIDs), forKey: "favoriteIDs") }
    }

    // MARK: - Datos
    /// Gasolineras que cumplen los filtros en todo el país, para el mapa
    @Published private(set) var mapStations: [Gasolinera] = []
    @Published private(set) var availableFuels: [FuelType] = FuelType.allCases
    /// Solo se han descargado las provincias cercanas
    @Published private(set) var isPartial = false
    /// Fecha de esos datos cercanos cuando no son de hoy
    @Published private(set) var partialDate: Date?
    /// Aviso para las fichas cuando los precios que se ven pueden no ser los actuales
    var priceNotice: String? {
        guard let date = isPartial ? partialDate : lastUpdated else { return nil }
        guard sourceEmpty || !Calendar.current.isDateInToday(date) else { return nil }
        let age = "Precios \(Format.priceAge(date)). Pueden haber cambiado."
        return sourceEmpty ? "El Ministerio no está publicando precios ahora. \(age)" : age
    }
    /// Cambia cada vez que varían los datos o los filtros
    @Published private(set) var dataRevision = 0
    @Published private(set) var gasolineras: [Gasolinera] = []
    @Published private(set) var filteredGasolineras: [Gasolinera] = []
    @Published private(set) var cheapestGasolineras: [Gasolinera] = []
    @Published private(set) var cheapestIDs: Set<String> = []
    @Published private(set) var lastUpdated: Date?
    @Published private(set) var isLoading = true
    @Published private(set) var isRefreshing = false
    @Published private(set) var errorMessage: String?
    /// Aviso no bloqueante cuando falla una actualización pero hay datos guardados
    @Published private(set) var refreshFailed = false
    /// El Ministerio está respondiendo sin precios
    @Published private(set) var sourceEmpty = false
    @Published private(set) var globalSearchResults: [Gasolinera] = []
    /// Texto al que corresponden los resultados, para no anunciar "sin resultados" antes de tiempo
    @Published private(set) var searchedQuery = ""

    /// Gasolinera que se ha pedido abrir desde el widget o un aviso
    @Published var linkedStation: Gasolinera?
    private var pendingStationID: String?

    // MARK: - Ubicación
    /// Sitio que se está explorando en lugar de la ubicación del usuario
    @Published private(set) var place: Place?
    var referenceLocation: CLLocationCoordinate2D? { place?.coordinate ?? userLocation }
    @Published private(set) var userLocation: CLLocationCoordinate2D?
    @Published private(set) var locationAuthorized = false
    @Published private(set) var locationDenied = false

    /// Última región visible del mapa, para conservarla al volver de la lista
    var lastMapRegion: MKCoordinateRegion?

    private let locationManager = CLLocationManager()
    private let refreshInterval: TimeInterval = 60 * 60
    private var searchTask: Task<Void, Never>?
    private var cacheLoaded = false
    private var requestedNearby = false

    override init() {
        let defaults = UserDefaults.standard
        selectedFuelType = defaults.string(forKey: "selectedFuelTypeRaw").flatMap(FuelType.init(rawValue:)) ?? .gasolina95
        fuelTankLiters = defaults.object(forKey: "fuelTankLiters") as? Double ?? 50
        radius = defaults.object(forKey: "searchRadius") as? Double ?? 5
        consumption = defaults.object(forKey: "consumption") as? Double ?? 6.5
        favoriteIDs = Set(defaults.stringArray(forKey: "favoriteIDs") ?? [])
        sortOption = defaults.string(forKey: "sortOption").flatMap(SortOption.init(rawValue:)) ?? .price
        onlyOpen = defaults.bool(forKey: "onlyOpen")
        networkFilter = Set(defaults.stringArray(forKey: "networkFilter") ?? [])
        super.init()

        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        locationManager.distanceFilter = 100

        NotificationCenter.default.addObserver(self, selector: #selector(appDidBecomeActive), name: UIApplication.didBecomeActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(appWillResignActive), name: UIApplication.willResignActiveNotification, object: nil)

        // La carga de datos no espera a la ubicación
        Task { await loadInitialData() }
    }

    @objc private func appDidBecomeActive() {
        checkAuthorizationStatus()
        // El filtro de abiertas depende de la hora
        if onlyOpen { updateFilteredGasolineras() }
        if cacheLoaded { Task { await refreshIfStale() } }
    }

    @objc private func appWillResignActive() {
        locationManager.stopUpdatingLocation()
    }

    // MARK: - Permisos y ubicación
    func checkAuthorizationStatus() {
        let status = locationManager.authorizationStatus
        locationAuthorized = status == .authorizedWhenInUse || status == .authorizedAlways
        locationDenied = status == .denied || status == .restricted
        if locationAuthorized {
            locationManager.startUpdatingLocation()
        }
    }

    func requestLocationPermission() {
        locationManager.requestWhenInUseAuthorization()
    }

    func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        checkAuthorizationStatus()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        userLocation = location.coordinate
        // Siri y el widget buscan alrededor de la última ubicación conocida
        UserDefaults.standard.set(location.coordinate.latitude, forKey: "lastLatitude")
        UserDefaults.standard.set(location.coordinate.longitude, forKey: "lastLongitude")
        gasolineras = withDistances(gasolineras)
        updateFilteredGasolineras()
        loadNearbyIfFirstLaunch(location.coordinate)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // Core Location sigue buscando una posición cuando todavía no tiene una.
        if (error as? CLError)?.code == .locationUnknown { return }
        debugPrint("Error de localización: \(error.localizedDescription)")
    }

    // MARK: - Carga de datos
    /// Muestra al instante lo guardado y actualiza después en segundo plano
    private func loadInitialData() async {
        if let snapshot = await StationStore.shared.load() {
            apply(snapshot.stations, date: snapshot.savedAt)
        }
        cacheLoaded = true
        if let userLocation { loadNearbyIfFirstLaunch(userLocation) }
        await refreshIfStale()
    }

    /// Sin datos guardados, enseña primero la zona del usuario mientras llega el resto
    private func loadNearbyIfFirstLaunch(_ coordinate: CLLocationCoordinate2D) {
        guard cacheLoaded, lastUpdated == nil, !requestedNearby else { return }
        requestedNearby = true
        Task {
            let provinces = ProvinceIndex.nearest(to: coordinate)
            guard let nearby = try? await APIService.shared.fetchArea(provinces: provinces),
                  lastUpdated == nil else { return }
            isPartial = true
            partialDate = Calendar.current.isDateInToday(nearby.date) ? nil : nearby.date
            gasolineras = withDistances(nearby.stations)
            errorMessage = nil
            isLoading = false
            updateFilteredGasolineras()
        }
    }

    private func refreshIfStale() async {
        if let lastUpdated, Date().timeIntervalSince(lastUpdated) < refreshInterval { return }
        await refresh()
    }

    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        do {
            let result = try await APIService.shared.fetchGasolineras()
            sourceEmpty = false
            await applyAndSave(result, date: Date())
        } catch APIError.sinPrecios {
            await useLastPublished()
        } catch {
            sourceEmpty = false
            handleFailure(error)
        }
    }

    /// Sin precios actuales: se usa el último día publicado, si mejora lo guardado
    private func useLastPublished() async {
        sourceEmpty = true
        do {
            // Los datos parciales no cuentan como guardados
            if let last = try await APIService.shared.fetchLastPublished(newerThan: isPartial ? nil : lastUpdated) {
                await applyAndSave(last.stations, date: last.date)
            } else {
                refreshFailed = false
                isLoading = false
            }
        } catch {
            handleFailure(error)
        }
    }

    private func applyAndSave(_ stations: [Gasolinera], date: Date) async {
        apply(stations, date: date)
        do {
            try await StationStore.shared.save(stations, at: date)
        } catch {
            debugPrint("No se pudo guardar la caché: \(error.localizedDescription)")
        }
    }

    private func handleFailure(_ error: Error) {
        if gasolineras.isEmpty {
            errorMessage = error.localizedDescription
            isLoading = false
        } else {
            refreshFailed = true
        }
    }

    func retryLoading() {
        errorMessage = nil
        isLoading = true
        Task { await refresh() }
    }

    private func apply(_ stations: [Gasolinera], date: Date) {
        gasolineras = withDistances(stations)
        isPartial = false
        lastUpdated = date
        errorMessage = nil
        refreshFailed = false
        isLoading = false
        updateFilteredGasolineras()
    }

    private func withDistances(_ stations: [Gasolinera]) -> [Gasolinera] {
        let origin = referenceLocation.map { CLLocation(latitude: $0.latitude, longitude: $0.longitude) }
        return stations.map { station in
            var updated = station
            updated.distancia = nil
            if let origin, let lat = station.latitud, let lon = station.longitud {
                updated.distancia = origin.distance(from: CLLocation(latitude: lat, longitude: lon))
            }
            return updated
        }
    }

    // MARK: - Filtros y ordenación
    private var stationsInRadius: [Gasolinera] {
        let limit = radius * 1000
        return gasolineras.filter { ($0.distancia ?? .infinity) <= limit }
    }

    private func updateFilteredGasolineras() {
        let fuel = selectedFuelType
        let now = Date()
        let present = FuelType.allCases.filter { type in gasolineras.contains { $0.price(for: type) != nil } }
        availableFuels = present.isEmpty ? FuelType.allCases : present

        var matching = gasolineras.filter { $0.price(for: fuel) != nil }
        // Las favoritas se ven siempre, sean de la cadena que sean
        if !networkFilter.isEmpty && !showOnlyFavorites { matching = matching.filter(isInNetworkFilter) }
        if onlyOpen { matching = matching.filter { $0.isOpen(at: now) == true } }
        mapStations = showOnlyFavorites ? matching.filter { favoriteIDs.contains($0.id) } : matching

        // El mejor precio se refiere a lo que hay dentro del radio.
        let limit = radius * 1000
        let nearby = matching.filter { ($0.distancia ?? .infinity) <= limit }
        let minimum = nearby.compactMap { $0.price(for: fuel) }.min()
        // A igual precio, primero la más cercana
        cheapestGasolineras = nearby.filter { $0.price(for: fuel) == minimum }
            .sorted { ($0.distancia ?? .infinity) < ($1.distancia ?? .infinity) }
        cheapestIDs = Set(cheapestGasolineras.map(\.id))

        // Las favoritas se muestran aunque estén fuera del radio
        let list = showOnlyFavorites ? mapStations : nearby
        filteredGasolineras = list.sorted { a, b in
            let priceA = a.price(for: fuel) ?? .infinity, priceB = b.price(for: fuel) ?? .infinity
            let distanceA = a.distancia ?? .infinity, distanceB = b.distancia ?? .infinity
            switch sortOption {
            case .price: return priceA != priceB ? priceA < priceB : distanceA < distanceB
            case .distance: return distanceA < distanceB
            case .realCost: return (realCost(of: a) ?? .infinity) < (realCost(of: b) ?? .infinity)
            }
        }
        dataRevision += 1
        publishToWidget()
        resolvePendingStation()
        PriceAlerts.sync(favoriteIDs: favoriteIDs, stations: favoriteStations, fuel: fuel)
        // Una bajada que se descubre al abrir la app también se avisa
        if let lastUpdated, Date().timeIntervalSince(lastUpdated) < refreshInterval {
            let current = favoriteStations
            Task { await PriceWatch.process(current, date: lastUpdated) }
        }
    }

    private func isInNetworkFilter(_ station: Gasolinera) -> Bool {
        networkFilter.contains(station.network.id)
    }

    /// Donde buscar paradas de un viaje
    var routeStations: [Gasolinera] {
        networkFilter.isEmpty ? gasolineras : gasolineras.filter(isInNetworkFilter)
    }

    // MARK: - Descuentos
    func saveDiscount(_ discount: Discount) {
        DiscountBook.shared.save(discount)
        discountsChanged()
    }

    func removeDiscount(_ id: String) {
        DiscountBook.shared.remove(id)
        discountsChanged()
    }

    private func discountsChanged() {
        discounts = DiscountBook.shared.all
        updateFilteredGasolineras()
        // El contenido puede ser igual aunque cambien los precios de otro combustible
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Cadenas presentes en los datos, con las más extendidas primero
    func networks() -> [(network: StationNetwork, count: Int)] {
        var counts: [String: Int] = [:]
        var byRotulo: [String: StationNetwork] = [:]
        var found: [String: StationNetwork] = [:]
        for station in gasolineras {
            let network = byRotulo[station.rotulo] ?? station.network
            byRotulo[station.rotulo] = network
            found[network.id] = network
            counts[network.id, default: 0] += 1
        }
        return found.values.compactMap { network in
            let count = counts[network.id] ?? 0
            // Un rótulo que solo tiene una gasolinera no es una cadena
            return count > 1 || network.brand != nil ? (network, count) : nil
        }
        .sorted { $0.count != $1.count ? $0.count > $1.count : $0.network.name < $1.network.name }
    }

    var hasResultsIncludingClosed: Bool {
        gasolineras.contains { station in
            station.price(for: selectedFuelType) != nil && (showOnlyFavorites || networkFilter.isEmpty || isInNetworkFilter(station)) &&
                (showOnlyFavorites ? favoriteIDs.contains(station.id) : (station.distancia ?? .infinity) <= radius * 1000)
        }
    }

    var nextRadiusWithResults: Double? {
        guard !showOnlyFavorites else { return nil }
        let now = Date()
        let nearest = gasolineras.lazy.filter {
            $0.price(for: self.selectedFuelType) != nil && (self.networkFilter.isEmpty || self.isInNetworkFilter($0)) && (!self.onlyOpen || $0.isOpen(at: now) == true)
        }.compactMap(\.distancia).min()
        guard let nearest else { return nil }
        return FilterControlsView.radiusOptions.first { $0 > radius && $0 * 1000 >= nearest }
    }

    /// Coste de llenar el depósito incluyendo el desvío; `nil` sin precio o sin ubicación
    func realCost(of station: Gasolinera) -> Double? {
        guard let price = station.price(for: selectedFuelType), let distance = station.distancia else { return nil }
        return RefuelCost.total(price: price, liters: fuelTankLiters, distanceMeters: distance, consumption: consumption)
    }

    // MARK: - Explorar otro sitio
    func explore(_ newPlace: Place?) {
        guard newPlace != place else { return }
        lastMapRegion = nil
        showOnlyFavorites = false
        place = newPlace
        gasolineras = withDistances(gasolineras)
        updateFilteredGasolineras()
    }

    // MARK: - Enlaces
    func openStation(_ id: String) {
        pendingStationID = id
        resolvePendingStation()
    }

    private func resolvePendingStation() {
        guard let id = pendingStationID, let station = gasolineras.first(where: { $0.id == id }) else { return }
        pendingStationID = nil
        linkedStation = station
    }

    // MARK: - Widget y avisos
    var favoriteStations: [Gasolinera] {
        gasolineras.filter { favoriteIDs.contains($0.id) }
    }

    private func publishToWidget() {
        guard let lastUpdated else { return }
        let fuel = selectedFuelType
        let previous = WidgetSnapshot.load()
        let tracking = place == nil && userLocation != nil
        var nearbyByFuel: [String: [WidgetSnapshot.Station]] = [:]
        var favoritesByFuel: [String: [WidgetSnapshot.Station]] = [:]
        for candidate in availableFuels {
            // Explorar otro sitio no debe cambiar el "cerca de ti" del widget
            let nearby = tracking ? cheapestNearUser(candidate) : previous?.nearbyByFuel?[candidate.rawValue] ?? []
            if !nearby.isEmpty { nearbyByFuel[candidate.rawValue] = nearby }
            let favorites = favoriteStations.compactMap { station in
                station.price(for: candidate).map { WidgetSnapshot.Station(station, price: $0) }
            }
            .sorted { $0.price < $1.price }
            if !favorites.isEmpty { favoritesByFuel[candidate.rawValue] = Array(favorites.prefix(5)) }
        }
        var snapshot = WidgetSnapshot(fuel: fuel.rawValue, radius: radius, updated: lastUpdated,
                                      nearby: nearbyByFuel[fuel.rawValue] ?? [],
                                      favorites: favoritesByFuel[fuel.rawValue] ?? [],
                                      nearbyByFuel: nearbyByFuel, favoritesByFuel: favoritesByFuel)
        snapshot.latitude = tracking ? userLocation?.latitude : previous?.latitude
        snapshot.longitude = tracking ? userLocation?.longitude : previous?.longitude
        guard !snapshot.hasSameContent(as: previous) else { return }
        snapshot.save()
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func cheapestNearUser(_ fuel: FuelType) -> [WidgetSnapshot.Station] {
        let limit = radius * 1000
        return gasolineras
            .filter { ($0.distancia ?? .infinity) <= limit }
            .compactMap { station in station.price(for: fuel).map { WidgetSnapshot.Station(station, price: $0) } }
            .sorted { $0.price != $1.price ? $0.price < $1.price : ($0.distance ?? 0) < ($1.distance ?? 0) }
            .prefix(3).map { $0 }
    }

    // MARK: - Favoritas
    func toggleFavorite(_ station: Gasolinera) {
        if favoriteIDs.remove(station.id) == nil { favoriteIDs.insert(station.id) }
        updateFilteredGasolineras()
    }

    /// Medias dentro del radio para cada combustible
    func averagesInRadius() -> [FuelType: Double] {
        let nearby = stationsInRadius
        var result: [FuelType: Double] = [:]
        for fuel in FuelType.allCases {
            let prices = nearby.compactMap { $0.price(for: fuel) }
            if !prices.isEmpty { result[fuel] = prices.reduce(0, +) / Double(prices.count) }
        }
        return result
    }

    // MARK: - Búsqueda global
    func performGlobalSearch(query: String) {
        searchTask?.cancel()
        let terms = query.split(separator: " ").map(String.init)
        guard !terms.isEmpty else {
            globalSearchResults = []
            searchedQuery = query
            return
        }
        let stations = gasolineras

        searchTask = Task {
            // Espera breve para no buscar en cada pulsación
            try? await Task.sleep(nanoseconds: 250_000_000)
            if Task.isCancelled { return }
            let results = await Task.detached(priority: .userInitiated) {
                StationSearch.search(stations, terms: terms)
            }.value
            if !Task.isCancelled {
                globalSearchResults = results
                searchedQuery = query
            }
        }
    }
}
