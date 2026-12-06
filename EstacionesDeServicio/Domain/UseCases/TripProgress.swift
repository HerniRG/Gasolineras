import Foundation
import CoreLocation

/// Dónde va el conductor en su ruta y cuál es su próxima parada
struct TripProgress {
    /// Más allá de esto se considera que se ha salido de la ruta
    static let offRouteLimit = 600.0
    /// Se da por llegado a menos de esta distancia del final
    static let arrivalLimit = 300.0
    /// Una parada recién pasada sigue contando un momento, por si se está entrando en ella
    static let passedMargin = 300.0

    let along: Double
    let offset: Double
    /// Metros que faltan hasta el destino
    let remaining: Double
    let next: RouteStop?
    let metersToNext: Double?
    /// Paradas que quedan después de la próxima
    let stopsAfter: Int

    var isOffRoute: Bool { offset > Self.offRouteLimit }
    var hasArrived: Bool { remaining < Self.arrivalLimit && !isOffRoute }

    static func make(location: CLLocationCoordinate2D, path: RoutePath, stops: [RouteStop],
                     previousAlong: Double? = nil) -> TripProgress? {
        guard let position = path.project(location, after: previousAlong) else { return nil }
        let ahead = stops.filter { $0.along > position.along - passedMargin }.sorted { $0.along < $1.along }
        return TripProgress(along: position.along, offset: position.offset,
                            remaining: max(0, path.length - position.along),
                            next: ahead.first, metersToNext: ahead.first.map { max(0, $0.along - position.along) },
                            stopsAfter: max(0, ahead.count - 1))
    }
}
