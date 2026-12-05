import Foundation

/// Coste estimado de llenar el depósito contando el desvío de ida y vuelta
enum RefuelCost {
    /// La distancia disponible es en línea recta; por carretera suele ser mayor
    static let roadFactor = 1.3

    static func total(price: Double, liters: Double, distanceMeters: Double, consumption: Double) -> Double {
        let tripKm = distanceMeters / 1000 * roadFactor * 2
        return price * (liters + tripKm * consumption / 100)
    }
}
