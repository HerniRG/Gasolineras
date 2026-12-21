import Foundation
import CoreLocation

/// Datos que la app deja para el widget en el grupo compartido
struct WidgetSnapshot: Codable, Equatable {
    struct Station: Codable, Equatable, Identifiable {
        let id: String
        let name: String
        let town: String
        var price: Double
        let distance: Double?
        let municipalityID: String?
    }

    var fuel: String
    var radius: Double
    var updated: Date
    /// Las más baratas cerca del usuario
    var nearby: [Station]
    var favorites: [Station]
    /// Lo mismo para cada combustible, para que cada widget pueda mostrar el suyo
    var nearbyByFuel: [String: [Station]]?
    var favoritesByFuel: [String: [Station]]?
    /// Dónde estaba el usuario al calcular las cercanas
    var latitude: Double?
    var longitude: Double?

    var origin: CLLocationCoordinate2D? {
        guard let latitude, let longitude else { return nil }
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    /// Hay que recalcular las cercanas si no se sabe dónde se calcularon o el usuario se ha alejado
    func hasMoved(to coordinate: CLLocationCoordinate2D, threshold: CLLocationDistance = 500) -> Bool {
        guard let origin else { return true }
        return CLLocation(latitude: origin.latitude, longitude: origin.longitude)
            .distance(from: CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)) > threshold
    }

    /// Las más baratas alrededor de un punto, para cada combustible
    func recentered(on coordinate: CLLocationCoordinate2D, stations: [Gasolinera], date: Date) -> WidgetSnapshot {
        var result = self
        var byFuel: [String: [Station]] = [:]
        for fuel in FuelType.allCases {
            let cheapest = CheapestFinder.ranked(stations, fuel: fuel, from: coordinate, radiusKm: radius).prefix(3)
                .compactMap { station in station.price(for: fuel).map { Station(station, price: $0) } }
            if !cheapest.isEmpty { byFuel[fuel.rawValue] = cheapest }
        }
        result.nearby = byFuel[fuel] ?? []
        result.nearbyByFuel = byFuel
        result.latitude = coordinate.latitude
        result.longitude = coordinate.longitude
        result.updated = date
        return result
    }

    /// Las de un combustible; sin indicarlo o con el de la app, las de siempre
    func nearby(for fuel: String?) -> [Station] {
        guard let fuel, fuel != self.fuel else { return nearby }
        return nearbyByFuel?[fuel] ?? []
    }

    func favorites(for fuel: String?) -> [Station] {
        guard let fuel, fuel != self.fuel else { return favorites }
        return favoritesByFuel?[fuel] ?? []
    }

    static let appGroup = "group.herni.rg.EstacionesDeServicio"
    private static let key = "widgetSnapshot"

    static func load(from defaults: UserDefaults? = UserDefaults(suiteName: appGroup)) -> WidgetSnapshot? {
        defaults?.data(forKey: key).flatMap { try? JSONDecoder().decode(WidgetSnapshot.self, from: $0) }
    }

    func save(to defaults: UserDefaults? = UserDefaults(suiteName: appGroup)) {
        defaults?.set(try? JSONEncoder().encode(self), forKey: Self.key)
    }

    /// Mismo contenido, sin tener en cuenta la hora
    func hasSameContent(as other: WidgetSnapshot?) -> Bool {
        guard var other else { return false }
        other.updated = updated
        return other == self
    }
}

extension WidgetSnapshot.Station {
    init(_ station: Gasolinera, price: Double) {
        self.init(id: station.id, name: station.rotulo, town: station.localidadLegible, price: price,
                  distance: station.distancia, municipalityID: station.municipioID)
    }
}

enum DeepLink {
    static func station(_ id: String) -> URL { URL(string: "tugasolinera://gasolinera/\(id)")! }

    static func stationID(from url: URL) -> String? {
        url.scheme == "tugasolinera" && url.host == "gasolinera" ? url.pathComponents.dropFirst().first : nil
    }
}

extension WidgetSnapshot {
    static let sample = WidgetSnapshot(
        fuel: FuelType.gasolina95.rawValue, radius: 5, updated: Date(),
        nearby: [.init(id: "1", name: "GASOLINERA", town: "Madrid", price: 1.399, distance: 900, municipalityID: nil),
                 .init(id: "2", name: "ESTACIÓN", town: "Madrid", price: 1.429, distance: 1600, municipalityID: nil)],
        favorites: [.init(id: "1", name: "GASOLINERA", town: "Madrid", price: 1.399, distance: 900, municipalityID: nil)])
}
