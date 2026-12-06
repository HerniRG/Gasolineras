import SwiftUI
import MapKit

@MainActor
final class RouteModel: ObservableObject {
    @Published var origin: Place?          // nil: ubicación actual
    @Published var destination: Place?
    @Published var originText = ""
    @Published var destinationText = ""
    @Published var route: MKRoute?
    /// La ruta más rápida y, si lleva peajes, la alternativa que los evita
    @Published var fastest: MKRoute?
    @Published var tollFree: MKRoute?
    @Published var stops: [RouteStop] = [] { didSet { updateOpenStops() } }
    @Published var path = RoutePath([])
    /// Desvío real por carretera (un sentido, en metros) de las candidatas, calculado con el navegador de Apple
    @Published var detours: [String: RoadDetour] = [:]
    /// Las que no se sabe que estén cerradas a la hora de llegada: son las que se recomiendan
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

    private func updateOpenStops() {
        openStops = route.map { RoutePlanner.open(stops, length: path.length, travelTime: $0.expectedTravelTime) } ?? stops
    }

    /// Calcula el desvío real hasta una gasolinera, si aún no se conoce
    func ensureDetour(_ stop: RouteStop) async {
        guard detours[stop.id] == nil, let from = path.coordinate(at: stop.along) else { return }
        let request = MKDirections.Request()
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: from))
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: stop.station.coordinate))
        request.transportType = .automobile
        guard let route = try? await MKDirections(request: request).calculate().routes.first,
              !Task.isCancelled else { return }
        // Si mientras tanto cambió la ruta, este resultado ya no vale
        guard stops.contains(where: { $0.id == stop.id }) else { return }
        detours[stop.id] = RoadDetour(meters: route.distance, seconds: route.expectedTravelTime)
    }

    /// Las elegidas que quedan en la ruta actual, en orden de paso
    var myStops: [RouteStop] { stops.filter { chosen.contains($0.id) } }

    func toggleStop(_ id: String) {
        if chosen.remove(id) == nil { chosen.insert(id) }
    }

    /// Paradas por las que pasar al navegar, contando además la indicada
    func stations(including station: Gasolinera) -> [Gasolinera] {
        stops.filter { chosen.contains($0.id) || $0.id == station.id }.map(\.station)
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
