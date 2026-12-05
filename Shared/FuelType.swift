import Foundation

enum FuelType: String, CaseIterable, Identifiable, Sendable {
    case gasolina95 = "Gasolina 95"
    case gasolina95Premium = "Gasolina 95 Premium"
    case gasolina98 = "Gasolina 98"
    case gasoleoA = "Gasóleo A"
    case gasoleoPremium = "Gasóleo Premium"
    case dieselRenovable = "Diésel Renovable"
    case gasoleoB = "Gasóleo B"
    case glp = "GLP"
    case gnc = "GNC"
    case gnl = "GNL" // Gas Natural Licuado
    case hidrogeno = "Hidrógeno"
    case bioetanol = "Bioetanol"
    case biodiesel = "Biodiesel"
    case esterMetilico = "Éster Metílico"
    case adblue = "AdBlue"

    var id: String { self.rawValue }

    var displayName: String {
        // El gasóleo B es solo para uso agrícola e industrial
        self == .gasoleoB ? "Gasóleo B (agrícola)" : rawValue
    }

    /// Código del producto en la API del Ministerio, usado para el histórico
    var productID: String? {
        switch self {
        case .gasolina95: return "1"
        case .gasolina95Premium: return "20"
        case .gasolina98: return "3"
        case .gasoleoA: return "4"
        case .gasoleoPremium: return "5"
        case .dieselRenovable: return "27"
        case .gasoleoB: return "6"
        case .glp: return "17"
        case .gnc: return "18"
        case .gnl: return "19"
        case .hidrogeno: return "22"
        case .bioetanol: return "16"
        case .biodiesel: return "8"
        case .adblue: return "26"
        case .esterMetilico: return nil
        }
    }
}
