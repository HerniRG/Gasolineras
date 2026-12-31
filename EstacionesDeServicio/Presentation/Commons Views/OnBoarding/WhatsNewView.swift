import SwiftUI

/// Novedades para quien ya tenía la app instalada.
struct WhatsNewView: View {
    static let version = "1.8"
    static let seenKey = "whatsNewSeen"

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                FeatureRow(icon: "percent", color: .accentColor, title: "Tus descuentos",
                           text: "Añádelos por gasolinera o por cadena y verás lo que pagas tú en toda la app.")
                FeatureRow(icon: "barcode", color: .accentColor, title: "Tu tarjeta a mano",
                           text: "Guárdala junto al descuento y enséñala en caja desde la ficha.")
                FeatureRow(icon: "bell", color: .accentColor, title: "Avisos de bajada mejorados",
                           text: "Se comprueban más a menudo, también desde el widget, y no se pierden al abrir la app.")
                FeatureRow(icon: "fuelpump", color: .accentColor, title: "Filtra por cadenas",
                           text: "Muestra solo las gasolineras de las cadenas que usas.")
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
