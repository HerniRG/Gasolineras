import SwiftUI

/// Novedades para quien ya tenía la app instalada.
struct WhatsNewView: View {
    static let version = "1.5"
    static let seenKey = "whatsNewSeen"

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                FeatureRow(icon: "list.bullet", color: .accentColor, title: "Precios de un vistazo",
                           text: "El combustible y los filtros quedan a la vista. Cada estación muestra el precio, la distancia y si está abierta.")
                FeatureRow(icon: "arrow.triangle.turn.up.right.diamond", color: .accentColor, title: "Indicaciones desde el mapa",
                           text: "Elige una estación y toca «Cómo llegar» para abrir tu navegador.")
                FeatureRow(icon: "magnifyingglass", color: .accentColor, title: "Busca en cualquier ciudad",
                           text: "Puedes consultar otra zona aunque no tengas activada la ubicación.")
            }
            .navigationTitle("Novedades")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Listo") { dismiss() }
                }
            }
        }
    }
}

#Preview {
    WhatsNewView()
}
