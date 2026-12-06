import ActivityKit

/// Lo que muestra la Live Activity del viaje en la pantalla de bloqueo y en la Dynamic Island
struct TripActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var stopName: String?
        var stopTown: String?
        var stopPrice: Double?
        var metersToStop: Double?
        var metersLeft: Double
        /// Paradas que quedan después de la próxima
        var stopsAfter: Int
        var offRoute: Bool
    }

    var destination: String
    var fuel: String
}
