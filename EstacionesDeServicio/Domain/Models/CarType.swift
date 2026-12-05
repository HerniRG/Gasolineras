import Foundation

/// Valores orientativos para rellenar los datos del coche de un toque
enum CarType: String, CaseIterable, Identifiable {
    case moto125 = "Moto 125"
    case moto = "Moto"
    case urbano = "Urbano"
    case compacto = "Compacto"
    case berlina = "Berlina"
    case suv = "SUV"
    case furgoneta = "Furgoneta"

    var id: String { rawValue }

    var liters: Double {
        switch self {
        case .moto125: return 8
        case .moto: return 15
        case .urbano: return 40
        case .compacto: return 50
        case .berlina: return 60
        case .suv: return 55
        case .furgoneta: return 70
        }
    }

    /// Litros cada 100 km
    var consumption: Double {
        switch self {
        case .moto125: return 2.5
        case .moto: return 4.5
        case .urbano: return 5.5
        case .compacto: return 6
        case .berlina: return 6.5
        case .suv: return 7
        case .furgoneta: return 8.5
        }
    }

    /// Nombre del icono en el catálogo compartido
    var iconName: String {
        switch self {
        case .moto125: return "moped"
        case .moto: return "motorbike"
        case .urbano: return "car-hatchback"
        case .compacto: return "car"
        case .berlina: return "car-side"
        case .suv: return "car-estate"
        case .furgoneta: return "van-utility"
        }
    }

    static let litersRange: ClosedRange<Double> = 2...150
    static let consumptionRange: ClosedRange<Double> = 1.5...25

    /// El tipo cuyos valores coinciden; `nil` si se han ajustado a mano
    static func matching(liters: Double, consumption: Double) -> CarType? {
        allCases.first { $0.liters == liters && abs($0.consumption - consumption) < 0.01 }
    }

    /// Lee un número escrito con coma o punto, si está dentro de los límites
    static func parse(_ text: String, in range: ClosedRange<Double>) -> Double? {
        Double(text.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces))
            .flatMap { range.contains($0) ? $0 : nil }
    }
}
