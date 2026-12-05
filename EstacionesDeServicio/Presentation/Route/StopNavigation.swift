import SwiftUI
import CoreLocation

/// Abre el navegador con la gasolinera como parada intermedia, sin perder el destino
enum StopNavigation: String, CaseIterable, Identifiable {
    case appleMaps = "Apple Maps"
    case googleMaps = "Google Maps"

    var id: String { rawValue }

    /// Apple Maps admite paradas en sus enlaces desde iOS 18.4
    static var available: [StopNavigation] {
        if #available(iOS 18.4, *) { return allCases }
        return [.googleMaps]
    }

    /// Solo Apple Maps admite pedir en el enlace que se eviten los peajes
    func url(origin: CLLocationCoordinate2D?, stop: CLLocationCoordinate2D, destination: CLLocationCoordinate2D,
             avoidTolls: Bool = false) -> URL? {
        func text(_ c: CLLocationCoordinate2D) -> String { "\(c.latitude),\(c.longitude)" }
        var components: URLComponents
        var items: [URLQueryItem]
        switch self {
        case .appleMaps:
            components = URLComponents(string: "https://maps.apple.com/directions")!
            items = [.init(name: "destination", value: text(destination)), .init(name: "waypoint", value: text(stop)),
                     .init(name: "mode", value: "driving")]
            if let origin { items.append(.init(name: "source", value: text(origin))) }
            if avoidTolls { items.append(.init(name: "avoid", value: "tolls")) }
        case .googleMaps:
            components = URLComponents(string: "https://www.google.com/maps/dir/")!
            items = [.init(name: "api", value: "1"), .init(name: "destination", value: text(destination)),
                     .init(name: "waypoints", value: text(stop)), .init(name: "travelmode", value: "driving")]
            if let origin { items.append(.init(name: "origin", value: text(origin))) }
        }
        components.queryItems = items
        return components.url
    }
}

struct StopNavigationButton: View {
    let station: Gasolinera
    /// `nil` cuando se sale desde la ubicación actual
    let origin: CLLocationCoordinate2D?
    let destination: CLLocationCoordinate2D
    let avoidTolls: Bool

    @Environment(\.openURL) private var openURL
    @AppStorage(SettingsKey.navigationApp) private var preferred = ""
    @State private var choosing = false

    var body: some View {
        Button {
            if let app = StopNavigation.available.first(where: { $0.rawValue == preferred }) {
                open(app)
            } else {
                choosing = true
            }
        } label: {
            Label("Navegar parando aquí", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                .font(.subheadline.weight(.semibold))
        }
        .buttonStyle(.borderless)
        .confirmationDialog("Añadir \(station.rotulo) como parada", isPresented: $choosing, titleVisibility: .visible) {
            ForEach(StopNavigation.available) { app in
                Button(app.rawValue) { open(app) }
            }
            Button("Cancelar", role: .cancel) { }
        } message: {
            if avoidTolls { Text("Google Maps usa su propio ajuste de peajes.") }
        }
    }

    private func open(_ app: StopNavigation) {
        if let url = app.url(origin: origin, stop: station.coordinate, destination: destination, avoidTolls: avoidTolls) {
            openURL(url)
        }
    }
}
