import Foundation

/// Coste estimado de llenar el depósito contando el desvío de ida y vuelta
enum RefuelCost {
    /// La distancia disponible es en línea recta; por carretera suele ser mayor
    static let roadFactor = 1.3

    /// `roadMeters` es la mitad de lo que añade al viaje el desvío real; sin él se estima desde la línea recta
    static func total(price: Double, liters: Double, distanceMeters: Double, consumption: Double,
                      roadMeters: Double? = nil) -> Double {
        let tripKm = (roadMeters ?? distanceMeters * roadFactor) / 1000 * 2
        return price * (liters + tripKm * consumption / 100)
    }
}
