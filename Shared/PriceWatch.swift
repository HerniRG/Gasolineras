import Foundation
import UserNotifications

/// Vigilancia de las favoritas. Vive en el grupo compartido para que la puedan comprobar
/// tanto la app como los widgets, que iOS despierta aunque la app esté cerrada.
struct PriceWatch: Codable, Equatable {
    struct Station: Codable, Equatable {
        let id: String
        let municipalityID: String
    }

    var enabled = false
    var threshold = PriceDrop.defaultThreshold
    var fuel = FuelType.gasolina95.rawValue
    var stations: [Station] = []
    /// Últimos precios oficiales conocidos, por combustible y gasolinera
    var baseline: [String: [String: Double]] = [:]
    var lastCheck: Date?
    /// Mientras el servidor esté publicando, avisa él y aquí no se repite
    var serverActiveUntil: Date?

    private static let key = "priceWatch"
    private static var sharedDefaults: UserDefaults? { UserDefaults(suiteName: WidgetSnapshot.appGroup) }

    static func load(from defaults: UserDefaults? = sharedDefaults) -> PriceWatch {
        defaults?.data(forKey: key).flatMap { try? JSONDecoder().decode(PriceWatch.self, from: $0) } ?? PriceWatch()
    }

    func save(to defaults: UserDefaults? = sharedDefaults) {
        defaults?.set(try? JSONEncoder().encode(self), forKey: Self.key)
    }

    /// Actualiza la lista de favoritas. De las que aún no estén cargadas se conserva lo que había.
    mutating func watch(ids: Set<String>, loaded: [Gasolinera]) {
        var known = Dictionary(stations.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
        for station in loaded {
            if let municipality = station.municipioID {
                known[station.id] = Station(id: station.id, municipalityID: municipality)
            }
        }
        stations = ids.compactMap { known[$0] }.sorted { $0.id < $1.id }
    }

    /// Compara con los precios conocidos y devuelve las bajadas. Se usa el precio oficial,
    /// para que poner un descuento no parezca una bajada.
    mutating func evaluate(_ current: [Gasolinera]) -> [PriceDrop.Drop] {
        guard let type = FuelType(rawValue: fuel) else { return [] }
        let watched = Set(stations.map(\.id))
        let prices = current.reduce(into: [String: Double]()) {
            if watched.contains($1.id) { $0[$1.id] = $1.listPrice(for: type) }
        }
        let previous = baseline[fuel] ?? [:]
        let drops = PriceDrop.detect(previous: previous, current: prices, threshold: threshold)
        baseline[fuel] = PriceDrop.baseline(previous: previous, current: prices, drops: drops)
        return drops
    }

    /// Unos precios anteriores a la última comprobación harían repetir el aviso
    func isOutdated(_ date: Date) -> Bool {
        lastCheck.map { date < $0 } ?? false
    }

    /// Guarda lo evaluado y avisa de las bajadas. `date` es cuándo se consultaron los precios.
    static func process(_ current: [Gasolinera], date: Date) async {
        var watch = load()
        guard watch.enabled, !current.isEmpty, !watch.isOutdated(date) else { return }
        let drops = watch.evaluate(current)
        watch.lastCheck = date
        watch.save()
        if let until = watch.serverActiveUntil, until > Date() { return }
        await notify(drops, stations: current, fuel: watch.fuel)
    }

    /// Consulta los precios actuales de las favoritas. `minimumInterval` evita repetir consultas seguidas.
    static func check(minimumInterval: TimeInterval = 0) async {
        let watch = load()
        guard watch.enabled, !watch.stations.isEmpty else { return }
        if let last = watch.lastCheck, Date().timeIntervalSince(last) < minimumInterval { return }

        var current: [Gasolinera] = []
        var answered = false
        for municipality in Set(watch.stations.map(\.municipalityID)) {
            if Task.isCancelled { break }
            if let stations = try? await APIService.shared.fetchGasolineras(municipality: municipality) {
                current += stations
                answered = true
            }
        }
        if answered { await process(current, date: Date()) }
    }

    private static func notify(_ drops: [PriceDrop.Drop], stations: [Gasolinera], fuel: String) async {
        guard let type = FuelType(rawValue: fuel) else { return }
        for drop in drops.prefix(3) {
            guard let station = stations.first(where: { $0.id == drop.stationID }) else { continue }
            let content = UNMutableNotificationContent()
            content.title = "Ha bajado en \(Format.placeName(station.rotulo))"
            content.body = "\(type.displayName): \(Format.price(drop.new)), antes \(Format.price(drop.old)). \(station.localidadLegible)"
            if let price = station.price(for: type), price < drop.new {
                content.body += ". Con tu descuento, \(Format.price(price))"
            }
            content.sound = .default
            content.userInfo = ["stationID": station.id]
            try? await UNUserNotificationCenter.current().add(
                UNNotificationRequest(identifier: "bajada-\(station.id)", content: content, trigger: nil))
        }
    }
}
