import SwiftUI
import UIKit

/// Distintivo de marca. Si el catálogo tiene una imagen `brand-<id>` la usa; si no, color e iniciales.
/// Sin marca reconocida se dibuja un surtidor, para que todas las gasolineras lleven distintivo.
struct BrandBadge: View {
    let brand: Brand?
    var size: CGFloat = 20
    var cornerRadius: CGFloat?

    var body: some View {
        Group {
            if let brand, UIImage(named: "brand-\(brand.id)") != nil {
                Image("brand-\(brand.id)").resizable().scaledToFit()
                    .shadow(color: .black.opacity(size > 24 ? 0.12 : 0), radius: 1.5, y: 1)
            } else if let brand {
                Circle()
                    .fill(brand.color)
                    .overlay(
                        Text(brand.short)
                            .font(.system(size: size * (brand.short.count > 1 ? 0.42 : 0.58), weight: .heavy, design: .rounded))
                            .foregroundStyle(brand.darkText ? Color.black.opacity(0.8) : .white)
                            .minimumScaleFactor(0.6)
                    )
            } else {
                Color.white
                    .overlay(MDIcon(name: "gas-station", size: size * 0.68).foregroundStyle(Color("marca")))
                    .overlay(RoundedRectangle(cornerRadius: cornerRadius ?? size * 0.25, style: .continuous)
                        .strokeBorder(Color.black.opacity(0.12)))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius ?? size * 0.25, style: .continuous))
        .accessibilityHidden(true)
    }
}
