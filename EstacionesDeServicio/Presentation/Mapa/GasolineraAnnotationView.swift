import SwiftUI

extension PriceTier {
    var color: Color {
        switch self {
        case .cheap: return Color(red: 0.10, green: 0.55, blue: 0.27)
        case .medium: return Color(red: 0.80, green: 0.45, blue: 0.00)
        case .expensive: return Color(red: 0.75, green: 0.18, blue: 0.16)
        }
    }
}

/// Marcador de una gasolinera: el precio es el propio pin
struct PricePin: View {
    let price: Double
    let tier: PriceTier
    let isCheapest: Bool
    let isSelected: Bool
    var brand: Brand?

    /// Esquina del pin; el logo usa la misma menos el margen, para que los bordes queden paralelos
    static let radius: CGFloat = 10

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                if let brand { BrandBadge(brand: brand, size: 24, cornerRadius: PricePin.radius - 3) }
                if isCheapest { Image(systemName: "star.fill").foregroundStyle(.yellow) }
                Text(Format.price(price))
            }
            .font(.caption.bold().monospacedDigit())
            .foregroundStyle(.white)
            .padding(.leading, brand == nil ? 8 : 3)
            .padding(.trailing, 8)
            .padding(.vertical, brand == nil ? 5 : 3)
            .background(tier.color, in: RoundedRectangle(cornerRadius: Self.radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Self.radius, style: .continuous).stroke(.white, lineWidth: isSelected ? 2.5 : 1))
            Image(systemName: "arrowtriangle.down.fill")
                .font(.system(size: 8))
                .foregroundStyle(tier.color)
                .offset(y: -1)
        }
        .shadow(color: .black.opacity(0.25), radius: 3, y: 2)
        .scaleEffect(isSelected ? 1.2 : 1, anchor: .bottom)
    }
}

/// Grupo de gasolineras: número y precio más bajo
struct ClusterBubble: View {
    let cluster: StationCluster

    private var size: CGFloat {
        min(42 + CGFloat(log10(Double(cluster.count))) * 5, 58)
    }

    var body: some View {
        VStack(spacing: 0) {
            Text("\(cluster.count)")
                .font(.subheadline.bold())
            Text(Format.price(cluster.minPrice).replacingOccurrences(of: " €", with: ""))
                .font(.system(size: 10, weight: .semibold).monospacedDigit())
        }
        .foregroundStyle(.white)
        .frame(width: size, height: size)
        .background(cluster.tier.color, in: Circle())
        .overlay(Circle().stroke(.white, lineWidth: 2))
        .background(Circle().fill(cluster.tier.color.opacity(0.25)).padding(-5))
        .shadow(color: .black.opacity(0.2), radius: 4, y: 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(cluster.count) gasolineras, desde \(Format.price(cluster.minPrice))")
    }
}
