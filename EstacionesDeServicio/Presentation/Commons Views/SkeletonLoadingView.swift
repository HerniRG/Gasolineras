import SwiftUI

/// La lista reserva las mismas filas y el mismo indicador de navegación mientras llegan los precios.
struct SkeletonLoadingView: View {
    var body: some View {
        List(0..<8, id: \.self) { _ in
            NavigationLink {
                EmptyView()
            } label: {
                // El brillo va en cada fila: sobre la lista entera se ve como un bloque
                GasolineraRow(gasolinera: nil)
                    .redacted(reason: .placeholder)
                    .shimmerEffect()
            }
        }
        .listStyle(.plain)
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Cargando precios")
    }
}
