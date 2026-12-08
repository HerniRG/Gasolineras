import SwiftUI
import MapKit

/// Lo necesario para recuperar el viaje si la app se cierra a mitad de camino
struct SavedTrip: Codable, Equatable {
    struct Point: Codable, Equatable {
        let name: String
        let latitude: Double
        let longitude: Double

        var coordinate: CLLocationCoordinate2D { .init(latitude: latitude, longitude: longitude) }
        var place: Place { Place(name: name, coordinate: coordinate) }

        init(name: String, coordinate: CLLocationCoordinate2D) {
            self.name = name
            latitude = coordinate.latitude
            longitude = coordinate.longitude
        }
    }

    /// `nil`: se salió desde la ubicación actual, que entonces era `start`
    let origin: Point?
    let start: Point
    let destination: Point
    let fuelLevel: Double?
    let chosen: Set<String>
    let savedAt: Date

    static let key = "savedTrip"
    /// Pasado un día ya no es el mismo viaje
    static let lifetime: TimeInterval = 24 * 3600

    static func load(from defaults: UserDefaults, now: Date = Date()) -> SavedTrip? {
        guard let data = defaults.data(forKey: key), let trip = try? JSONDecoder().decode(SavedTrip.self, from: data),
              now.timeIntervalSince(trip.savedAt) < lifetime else { return nil }
        return trip
    }

    func save(to defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }
}

@MainActor
final class RouteModel: ObservableObject {
    private let defaults: UserDefaults?
    /// Viaje recuperado cuya ruta aún no se ha vuelto a calcular
    private(set) var restoring: SavedTrip?
    /// Punto del que sale la ruta calculada
    var start: CLLocationCoordinate2D?

    /// Sin `defaults` no se guarda ni se recupera nada
    init(defaults: UserDefaults? = nil) {
        self.defaults = defaults
        guard let defaults, let trip = SavedTrip.load(from: defaults) else { return }
        restoring = trip
        origin = trip.origin?.place
        originText = trip.origin?.name ?? ""
        destination = trip.destination.place
        destinationText = trip.destination.name
        fuelLevel = trip.fuelLevel
    }

    /// Guarda el viaje en curso. Mientras se está recuperando no, para no pisar las paradas elegidas
    func saveTrip(now: Date = Date()) {
        guard let defaults, restoring == nil, path.length > 0, let start, let destination else { return }
        SavedTrip(origin: origin.map { .init(name: $0.name, coordinate: $0.coordinate) },
                  start: .init(name: origin?.name ?? "Mi ubicación", coordinate: start),
                  destination: .init(name: destination.name, coordinate: destination.coordinate),
                  fuelLevel: fuelLevel, chosen: chosen, savedAt: now).save(to: defaults)
    }

    /// Con la ruta ya calculada se devuelven las paradas elegidas
    func finishRestoring() {
        if let trip = restoring, trip.destination.place == destination {
            chosen = trip.chosen
        }
        restoring = nil
    }

    func forgetTrip() {
        restoring = nil
        defaults?.removeObject(forKey: SavedTrip.key)
    }

    @Published var origin: Place?          // nil: ubicación actual
    @Published var destination: Place?
    @Published var originText = ""
    @Published var destinationText = ""
    @Published var route: MKRoute?
    /// La ruta más rápida y, si lleva peajes, la alternativa que los evita
    @Published var fastest: MKRoute?
    @Published var tollFree: MKRoute?
    /// Las cercanas al trazado, incluidas las que al medirlas obligan a salir de la ruta
    @Published var stops: [RouteStop] = [] { didSet { updateOpenStops() } }
    @Published var path = RoutePath([])
    /// Desvío real por carretera de las ya comprobadas, calculado con el navegador de Apple
    @Published var detours: [String: RoadDetour] = [:] { didSet { updateOpenStops() } }
    /// Se están pidiendo desvíos, así que el orden aún puede cambiar
    @Published private(set) var isMeasuring = false
    /// Apple pide esperar: no se hace esperar al usuario, que decide sin la comprobación
    @Published private(set) var isThrottled = false
    /// Las del camino que no se sabe que estén cerradas a la hora de llegada: son las que se recomiendan
    private(set) var openStops: [RouteStop] = []
    /// Parte del depósito disponible al salir; `nil` si no se indica
    @Published var fuelLevel: Double?
    @Published var selectedStretch: Int?
    @Published var isLoading = false
    @Published var message: String?
    /// Gasolineras que el usuario ha elegido como paradas
    @Published var chosen: Set<String> = []

    /// Hora estimada de paso por un punto de la ruta, saliendo ahora
    func arrival(at along: Double) -> Date? {
        route.map { RoutePlanner.arrival(along: along, length: path.length, travelTime: $0.expectedTravelTime) }
    }

    /// Las que están en el camino o aún no se han comprobado
    var onRouteStops: [RouteStop] { stops.filter { detours[$0.id]?.isOnRoute != false } }

    private func updateOpenStops() {
        openStops = route.map { RoutePlanner.open(onRouteStops, length: path.length, travelTime: $0.expectedTravelTime) } ?? onRouteStops
    }

    /// Apple admite unas 50 consultas por minuto en toda la app. Las comprobaciones no pasan de 42,
    /// para que siempre quede hueco para calcular una ruta
    static let checkBudget = 42
    private static var checkTimes: [Date] = []

    /// Reserva consultas del cupo del último minuto; `false` si no caben
    static func reserveChecks(_ count: Int, now: Date = Date()) -> Bool {
        checkTimes.removeAll { now.timeIntervalSince($0) >= 60 }
        guard checkTimes.count + count <= checkBudget else { return false }
        checkTimes += Array(repeating: now, count: count)
        return true
    }

    /// Distancia antes y después de la gasolinera entre la que se compara el viaje con y sin parar
    private static let detourWindow = 8_000.0

    /// Calcula el desvío real hasta una gasolinera, si aún no se conoce.
    /// Devuelve `false` si Apple pide esperar por haber hecho demasiadas consultas seguidas
    @discardableResult
    func ensureDetour(_ stop: RouteStop) async -> Bool {
        let window = Self.detourWindow
        guard detours[stop.id] == nil,
              let before = path.coordinate(at: max(0, stop.along - window)),
              let after = path.coordinate(at: min(path.length, stop.along + window)) else { return true }
        guard Self.reserveChecks(3) else { return false }
        let avoidsTolls = route != nil && route === tollFree
        var throttled = false
        func drive(_ from: CLLocationCoordinate2D, _ to: CLLocationCoordinate2D) async -> MKRoute? {
            let request = MKDirections.Request()
            request.source = MKMapItem(placemark: MKPlacemark(coordinate: from))
            request.destination = MKMapItem(placemark: MKPlacemark(coordinate: to))
            request.transportType = .automobile
            request.tollPreference = avoidsTolls ? .avoid : .any
            do {
                return try await MKDirections(request: request).calculate().routes.first
            } catch {
                throttled = (error as? MKError)?.code == .loadingThrottled
                return nil
            }
        }
        guard let direct = await drive(before, after),
              let go = await drive(before, stop.station.coordinate),
              let back = await drive(stop.station.coordinate, after),
              !Task.isCancelled else { return !throttled }
        // Si mientras tanto cambió la ruta, este resultado ya no vale
        guard stops.contains(where: { $0.id == stop.id }) else { return true }
        detours[stop.id] = .extra(viaMeters: go.distance + back.distance, directMeters: direct.distance)
        return true
    }

    /// Alguna de estas está todavía pendiente de comprobar
    func isChecking(_ stops: [RouteStop]) -> Bool {
        isMeasuring && !isThrottled && stops.contains { detours[$0.id] == nil }
    }

    func cancelDetours() {
        detourTask?.cancel()
        isMeasuring = false
        isThrottled = false
    }

    /// Mide el desvío de las candidatas, una a una: al descartar una entra otra en su lugar, y es esa
    /// la que pasa delante. Si Apple pide esperar, se hace una pausa; la que no se pueda medir se deja
    func refineDetours(candidates: @escaping () -> [RouteStop], pause: Duration = .seconds(20),
                       measure: ((RouteStop) async -> Bool)? = nil) {
        cancelDetours()
        isMeasuring = candidates().contains { detours[$0.id] == nil }
        guard isMeasuring else { return }
        detourTask = Task {
            // Si la cancelan, de esto se encarga quien lo haya hecho
            defer {
                if !Task.isCancelled {
                    isMeasuring = false
                    isThrottled = false
                }
            }
            var failed = Set<String>()
            var waits = 0
            // El tope evita insistir sin fin
            for _ in 0..<80 where !Task.isCancelled {
                guard let stop = candidates().first(where: { detours[$0.id] == nil && !failed.contains($0.id) }) else { return }
                let done: Bool
                if let measure { done = await measure(stop) } else { done = await ensureDetour(stop) }
                isThrottled = !done
                if !done {
                    waits += 1
                    if waits > 6 { return }
                    try? await Task.sleep(for: pause)
                } else if detours[stop.id] == nil {
                    failed.insert(stop.id)
                }
            }
        }
    }

    /// Las elegidas que quedan en la ruta actual, en orden de paso
    var myStops: [RouteStop] { stops.filter { chosen.contains($0.id) } }

    func toggleStop(_ id: String) {
        if chosen.remove(id) == nil { chosen.insert(id) }
    }

    /// Cuántas paradas más admite la navegación
    var freeStops: Int { max(0, StopNavigation.maxStops - myStops.count) }

    /// Añade las que quepan, en el orden dado
    func addStops(_ new: [RouteStop]) {
        chosen.formUnion(new.filter { !chosen.contains($0.id) }.prefix(freeStops).map(\.id))
    }

    /// Repostajes que faltan, además de los elegidos, para llegar hasta una gasolinera
    func refuels(before stop: RouteStop, liters: Double, consumption: Double) -> [RouteStop] {
        guard let fuelLevel, !chosen.contains(stop.id) else { return [] }
        let full = liters / consumption * 100_000
        return RoutePlanner.plan(length: stop.along, stops: openStops, chosen: myStops.filter { $0.along < stop.along },
                                 currentRange: fuelLevel * full, fullRange: full) {
            RefuelCost.total(price: $0.price, liters: liters, distanceMeters: $0.offset, consumption: consumption,
                             roadMeters: (detours[$0.id]?.extraMeters ?? 0) / 2)
        }.stops
    }

    /// Quita las que ya se han dejado atrás, si se está viajando por la ruta desde la ubicación actual
    func ahead(_ list: [RouteStop], from location: CLLocationCoordinate2D?) -> [RouteStop] {
        guard origin == nil, let location, let position = path.project(location), position.offset < 1_000 else { return list }
        return list.filter { $0.along > position.along - 500 }
    }

    /// Paradas por las que pasar al navegar hacia una gasolinera: las elegidas, ella y las que hagan falta antes
    func navigationStops(including stop: RouteStop, refuels: [RouteStop], from location: CLLocationCoordinate2D?) -> [RouteStop] {
        let others = ahead(myStops + refuels, from: location).filter { $0.id != stop.id }
        return (others + [stop]).sorted { $0.along < $1.along }
    }

    /// Alcance hacia una gasolinera, contando las paradas elegidas; `nil` sin saber lo que hay en el depósito
    func reach(to along: Double, liters: Double, consumption: Double) -> FuelReach? {
        guard let fuelLevel else { return nil }
        let full = liters / consumption * 100_000
        return RoutePlanner.reach(before: along, stops: myStops, currentRange: fuelLevel * full, fullRange: full)
    }

    /// Búsqueda de gasolineras en curso; solo vale la última
    var stopsTask: Task<Void, Never>?
    var detourTask: Task<Void, Never>?
    /// Sigue el viaje en curso; vive con la ruta para no perderse al cambiar de pestaña
    let tracker = TripTracker()
}
