import Foundation

enum PriceDrop {
    /// Bajada mínima para avisar, en euros por litro
    static let defaultThreshold = 0.005
    static let thresholdKey = "alertThreshold"

    struct Drop: Equatable {
        let stationID: String
        let old: Double
        let new: Double
    }

    static func detect(previous: [String: Double], current: [String: Double],
                       threshold: Double = defaultThreshold) -> [Drop] {
        current.compactMap { id, price in
            guard let old = previous[id], old - price >= threshold - 0.00001 else { return nil }
            return Drop(stationID: id, old: old, new: price)
        }
        .sorted { $0.old - $0.new > $1.old - $1.new }
    }

    /// Precios con los que comparar la próxima vez. Una bajada que aún no llega al mínimo
    /// mantiene el precio anterior para que varias pequeñas seguidas acaben avisando.
    static func baseline(previous: [String: Double], current: [String: Double], drops: [Drop]) -> [String: Double] {
        let notified = Set(drops.map(\.stationID))
        return current.reduce(into: previous) { result, item in
            if let old = result[item.key], item.value < old, !notified.contains(item.key) { return }
            result[item.key] = item.value
        }
    }
}
