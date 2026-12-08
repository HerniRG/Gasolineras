import Foundation

/// Lo que añade al viaje parar en una gasolinera, medido por carretera
struct RoadDetour: Equatable {
    /// Metros de más frente a seguir de largo
    let extraMeters: Double

    /// Un área de servicio o una gasolinera a pie de carretera añade unos cientos de metros;
    /// salir de la autovía o cambiar de sentido, kilómetros
    var isOnRoute: Bool { extraMeters <= 500 }

    /// Compara pasar por la gasolinera (llegar y volver a la ruta) con seguir de largo
    static func extra(viaMeters: Double, directMeters: Double) -> RoadDetour {
        RoadDetour(extraMeters: max(0, viaMeters - directMeters))
    }
}
