import SwiftUI
import CoreLocation

/// Abre el navegador pasando por las gasolineras elegidas, sin perder el destino
enum StopNavigation: String, CaseIterable, Identifiable {
    case appleMaps = "Apple Maps"
    case googleMaps = "Google Maps"
    case waze = "Waze"

    var id: String { rawValue }

    /// Es lo que admite Google Maps en un enlace
    static let maxStops = 9

    /// Waze solo acepta un destino en sus enlaces
    var keepsDestination: Bool { self != .waze }

    /// Apple Maps admite paradas en sus enlaces desde iOS 18.4; Waze solo si está instalado
    @MainActor static var available: [StopNavigation] {
        allCases.filter { app in
            switch app {
            case .appleMaps:
                if #available(iOS 18.4, *) { return true }
                return false
            case .googleMaps: return true
            case .waze: return NavigationApp.installed.contains(.waze)
            }
        }
    }

    /// Solo Apple Maps admite pedir en el enlace que se eviten los peajes
    func url(origin: CLLocationCoordinate2D?, stops: [CLLocationCoordinate2D], destination: CLLocationCoordinate2D,
             avoidTolls: Bool = false) -> URL? {
        func text(_ c: CLLocationCoordinate2D) -> String { "\(c.latitude),\(c.longitude)" }
        var components: URLComponents
        var items: [URLQueryItem]
        switch self {
        case .appleMaps:
            components = URLComponents(string: "https://maps.apple.com/directions")!
            items = [.init(name: "destination", value: text(destination))]
                + stops.map { .init(name: "waypoint", value: text($0)) }
                + [.init(name: "mode", value: "driving")]
            if let origin { items.append(.init(name: "source", value: text(origin))) }
            if avoidTolls { items.append(.init(name: "avoid", value: "tolls")) }
        case .googleMaps:
            components = URLComponents(string: "https://www.google.com/maps/dir/")!
            items = [.init(name: "api", value: "1"), .init(name: "destination", value: text(destination)),
                     .init(name: "waypoints", value: stops.map(text).joined(separator: "|")),
                     .init(name: "travelmode", value: "driving")]
            if let origin { items.append(.init(name: "origin", value: text(origin))) }
        case .waze:
            components = URLComponents(string: "waze://")!
            items = [.init(name: "ll", value: text(stops.first ?? destination)), .init(name: "navigate", value: "yes")]
        }
        components.queryItems = items
        return components.url
    }
}

struct StopNavigationButton: View {
    /// En el orden en que se pasa por ellas
    let stations: [Gasolinera]
    /// `nil` cuando se sale desde la ubicación actual
    let origin: CLLocationCoordinate2D?
    let destination: CLLocationCoordinate2D
    let avoidTolls: Bool

    @Environment(\.openURL) private var openURL
    @AppStorage(SettingsKey.navigationApp) private var preferred = ""
    @State private var choosing = false

    private var title: String {
        stations.count > 1 ? "Navegar con \(stations.count) paradas" : "Navegar parando aquí"
    }

    var body: some View {
        Button {
            // Con Waze se pregunta siempre, porque no conserva el destino
            if let app = StopNavigation.available.first(where: { $0.rawValue == preferred }), app.keepsDestination {
                open(app)
            } else {
                choosing = true
            }
        } label: {
            Label(title, systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                .font(.subheadline.weight(.semibold))
        }
        .buttonStyle(.borderless)
        .confirmationDialog(stations.count > 1 ? "Ruta con \(stations.count) paradas" : "Parar en \(stations.first?.rotulo ?? "")",
                            isPresented: $choosing, titleVisibility: .visible) {
            ForEach(StopNavigation.available) { app in
                Button(label(app)) { open(app) }
            }
            Button("Cancelar", role: .cancel) { }
        } message: {
            Text(note)
        }
    }

    private func label(_ app: StopNavigation) -> String {
        if app.keepsDestination { return app.rawValue }
        return stations.count > 1 ? "Waze (solo hasta la 1.ª parada)" : "Waze (solo hasta la gasolinera)"
    }

    private var note: String {
        var parts: [String] = []
        if StopNavigation.available.contains(.waze) { parts.append("Waze no admite paradas en el camino.") }
        if avoidTolls { parts.append("Google Maps y Waze usan su propio ajuste de peajes.") }
        return parts.joined(separator: " ")
    }

    private func open(_ app: StopNavigation) {
        if let url = app.url(origin: origin, stops: stations.map(\.coordinate), destination: destination, avoidTolls: avoidTolls) {
            openURL(url)
        }
    }
}

extension StopNavigation {
    /// Navega hacia una gasolinera de la ruta sin saltarse los repostajes necesarios para llegar
    struct Toward: View {
        @ObservedObject var model: RouteModel
        let stop: RouteStop
        @EnvironmentObject private var viewModel: GasolinerasViewModel
        @AppStorage(SettingsKey.avoidTolls) private var avoidTolls = false

        var body: some View {
            if let destination = model.destination {
                let refuels = model.ahead(model.refuels(before: stop, liters: viewModel.fuelTankLiters,
                                                        consumption: viewModel.consumption), from: viewModel.userLocation)
                let stops = model.navigationStops(including: stop, refuels: refuels, from: viewModel.userLocation)
                VStack(alignment: .leading, spacing: 4) {
                    StopNavigationButton(stations: stops.map(\.station), origin: model.origin?.coordinate,
                                         destination: destination.coordinate, avoidTolls: avoidTolls)
                        .disabled(model.isChecking(refuels + [stop]))
                    if let first = refuels.first {
                        Text("Antes pasarás a repostar en \(first.station.rotulo) (\(first.station.localidadLegible), km \(Int(first.along / 1000)))\(refuels.count > 1 ? " y \(refuels.count - 1) más" : "").")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}

/// Avisa de que a una gasolinera no se llega, o se llega apurando, con lo que habrá en el depósito
struct FuelReachLabel: View {
    let status: FuelReach.Status

    var body: some View {
        switch status {
        case .fine:
            EmptyView()
        case .tight:
            label("Llegas muy justo", color: .orange)
        case .out:
            label("No llegas sin repostar antes", color: .red)
        }
    }

    private func label(_ text: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "fuelpump.exclamationmark.fill")
            Text(text)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(color)
    }
}

/// Añade o quita una gasolinera de las paradas del viaje
struct StopToggleButton: View {
    @ObservedObject var model: RouteModel
    let station: Gasolinera

    var body: some View {
        let added = model.chosen.contains(station.id)
        Button {
            model.toggleStop(station.id)
        } label: {
            Label(added ? "Quitar de mis paradas" : "Añadir como parada",
                  systemImage: added ? "minus.circle" : "plus.circle.fill")
                .font(.subheadline.weight(.semibold))
        }
        .buttonStyle(.borderless)
        .disabled(!added && model.myStops.count >= StopNavigation.maxStops)
        .sensoryFeedback(.selection, trigger: added)
    }
}
