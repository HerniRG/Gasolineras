import SwiftUI

/// Activa el seguimiento del viaje: la próxima parada y los km que faltan en la pantalla de bloqueo
struct TripTrackingRow: View {
    @ObservedObject var tracker: TripTracker
    let stops: [RouteStop]
    let start: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if tracker.isActive {
                Label(status, systemImage: "location.fill")
                    .font(.subheadline.weight(.semibold))
                Button("Dejar de seguir el viaje", role: .destructive) { tracker.stop() }
                    .font(.subheadline)
            } else {
                Button(action: start) {
                    Label("Seguir el viaje", systemImage: "location.fill")
                        .font(.subheadline.weight(.semibold))
                }
                .disabled(stops.isEmpty)
                Text(stops.isEmpty ? "Disponible cuando haya una parada en la ruta."
                     : "Muestra la próxima parada en la pantalla de bloqueo. Usa tu ubicación durante el viaje.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if let message = tracker.message {
                Text(message).font(.caption).foregroundStyle(.orange)
            }
        }
        .buttonStyle(.borderless)
    }

    private var status: String {
        guard let progress = tracker.progress else { return "Buscando tu posición…" }
        if progress.isOffRoute { return "Fuera de la ruta" }
        guard let next = progress.next, let meters = progress.metersToNext else { return "Sin más paradas en la ruta" }
        return "Próxima: \(Format.placeName(next.station.rotulo)), en \(Format.distance(meters))"
    }
}
