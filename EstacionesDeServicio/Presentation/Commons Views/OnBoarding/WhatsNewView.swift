import SwiftUI

/// Novedades para quien ya tenía la app instalada.
struct WhatsNewView: View {
    static let version = "1.7"
    static let seenKey = "whatsNewSeen"

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                FeatureRow(icon: "clock.arrow.circlepath", color: .accentColor, title: "Siempre con precios",
                           text: "Si el Ministerio no publica precios, verás los últimos disponibles con su fecha, en vez de un error.")
                FeatureRow(icon: "rectangle.split.2x1", color: .accentColor, title: "Widget Cerca y favoritas",
                           text: "Las más baratas cerca de ti y tus favoritas, juntas en un solo widget.")
                FeatureRow(icon: "location", color: .accentColor, title: "Widgets que te siguen",
                           text: "Las gasolineras cercanas del widget se actualizan cuando te mueves.")
                FeatureRow(icon: "point.topleft.down.to.point.bottomright.curvepath", color: .accentColor, title: "Ruta independiente",
                           text: "El combustible del viaje ya no cambia el de la lista ni el del mapa.")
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
