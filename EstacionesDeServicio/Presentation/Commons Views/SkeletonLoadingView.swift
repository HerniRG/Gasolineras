import SwiftUI

/// La lista reserva las mismas filas y el mismo indicador de navegación mientras llegan los precios.
struct SkeletonLoadingView: View {
    var body: some View {
        List(0..<8, id: \.self) { _ in
            NavigationLink {
                EmptyView()
            } label: {
                GasolineraRow(gasolinera: nil)
            }
        }
        .listStyle(.plain)
        .redacted(reason: .placeholder)
        .shimmerEffect()
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Cargando precios")
    }
}
