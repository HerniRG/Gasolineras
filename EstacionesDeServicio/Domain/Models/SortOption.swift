import Foundation

enum SortOption: String, CaseIterable, Identifiable {
    case price = "Precio"
    case distance = "Distancia"
    case realCost = "Coste real"

    var id: String { rawValue }

    var displayName: String { self == .realCost ? "Coste con desvío" : rawValue }
}
