import SwiftUI

/// Silueta de la lista mientras llegan los primeros precios
struct SkeletonLoadingView: View {
    var body: some View {
        List(0..<8, id: \.self) { _ in
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("GASOLINERA").font(.headline)
                    Text("Calle de ejemplo, 12, Localidad").font(.subheadline)
                    Text("1,0 km · Abierta").font(.caption)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 3) {
                    Text("1,000 €").font(.title3.bold())
                    Text("50,00 € el depósito").font(.caption)
                }
            }
            .padding(.vertical, 6)
        }
        .listStyle(.plain)
        .redacted(reason: .placeholder)
        .shimmerEffect()
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Cargando precios")
    }
}
