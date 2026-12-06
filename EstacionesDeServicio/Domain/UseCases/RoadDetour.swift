import Foundation

/// Lo que cuesta desviarse de la ruta hasta una gasolinera, medido por carretera en un sentido
struct RoadDetour: Equatable {
    let meters: Double
    let seconds: TimeInterval

    /// Tiempo que se pierde entre ir y volver a la ruta
    var roundTripSeconds: TimeInterval { seconds * 2 }
    /// Está tan cerca de la ruta que no se nota
    var isNegligible: Bool { roundTripSeconds < 60 }
}
