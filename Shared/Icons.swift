import SwiftUI

/// Icono de Material Design Icons guardado en el catálogo compartido
struct MDIcon: View {
    let name: String
    var size: CGFloat = 24

    var body: some View {
        Image("mdi-\(name)")
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

extension FuelType {
    var iconName: String {
        switch self {
        case .gasolina95, .gasolina95Premium, .gasolina98: return "gas-station"
        case .gasoleoA, .gasoleoPremium: return "gas-station-outline"
        case .dieselRenovable: return "sprout"
        case .gasoleoB: return "tractor"
        case .glp: return "fire"
        case .gnc, .gnl: return "leaf"
        case .hidrogeno: return "lightning-bolt"
        case .bioetanol, .biodiesel, .esterMetilico: return "barrel"
        case .adblue: return "water"
        }
    }

    /// Color del icono. En el gasóleo se sigue el negro de los surtidores
    var color: Color {
        switch self {
        case .gasolina95, .gasolina95Premium, .gasolina98: return Color("marca")
        case .gasoleoA, .gasoleoPremium: return .primary
        case .dieselRenovable: return Color("marca")
        case .gasoleoB: return .brown
        case .glp: return .orange
        case .gnc, .gnl: return .teal
        case .hidrogeno, .adblue: return .blue
        case .bioetanol, .biodiesel, .esterMetilico: return .purple
        }
    }

    /// Fondo de la tarjeta elegida, sobre el que el icono va en blanco
    var selectionColor: Color {
        self == .gasoleoA || self == .gasoleoPremium ? Color(white: 0.25) : color
    }
}
