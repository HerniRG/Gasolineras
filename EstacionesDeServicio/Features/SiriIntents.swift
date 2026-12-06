import AppIntents
import CoreLocation
import UIKit

/// Busca la gasolinera más barata cerca de la última ubicación, para Siri y los atajos
enum SiriLookup {
    struct Found {
        let station: Gasolinera
        let fuel: FuelType
        let price: Double
        let isOpen: Bool?
    }

    enum Outcome {
        case noLocation
        case nothing(fuel: FuelType, radiusKm: Double)
        case found(Found)
    }

    static func cheapest(fuel: FuelType?) async -> Outcome {
        let defaults = UserDefaults.standard
        guard let latitude = defaults.object(forKey: "lastLatitude") as? Double,
              let longitude = defaults.object(forKey: "lastLongitude") as? Double else { return .noLocation }
        let origin = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        let selected = fuel ?? defaults.string(forKey: "selectedFuelTypeRaw").flatMap(FuelType.init(rawValue:)) ?? .gasolina95
        let radius = defaults.object(forKey: "searchRadius") as? Double ?? 5

        let cached = await StationStore.shared.load()
        var stations = cached?.stations ?? []
        // Con precios antiguos se consulta solo la zona
        if cached.map({ Date().timeIntervalSince($0.savedAt) > 3600 }) ?? true,
           let fresh = try? await APIService.shared.fetchGasolineras(provinces: ProvinceIndex.nearest(to: origin, count: 3)) {
            stations = fresh
        }

        let ranked = CheapestFinder.ranked(stations, fuel: selected, from: origin, radiusKm: radius)
        // Una cerrada no sirve de nada ahora mismo: se prefiere la más barata que esté abierta
        guard let best = ranked.first(where: { $0.isOpen() != false }) ?? ranked.first,
              let price = best.price(for: selected) else { return .nothing(fuel: selected, radiusKm: radius) }
        return .found(Found(station: best, fuel: selected, price: price, isOpen: best.isOpen()))
    }
}

/// Lo que dice Siri
enum SiriAnswer {
    static let noLocation = "Abre Tu Gasolinera y activa la ubicación una vez para poder buscar cerca de ti."

    static func nothing(fuel: FuelType, radiusKm: Double) -> String {
        "No encuentro gasolineras con \(fuel.displayName) a menos de \(Int(radiusKm)) kilómetros."
    }

    static func cheapest(_ found: SiriLookup.Found) -> String {
        let station = found.station
        var text = "La más barata de \(found.fuel.displayName) es \(Format.placeName(station.rotulo)), en \(station.ubicacion): "
        text += "\(Format.price(found.price)), a \(Format.distance(station.distancia ?? 0))."
        switch found.isOpen {
        case true?: text += " Está abierta ahora."
        case false?: text += " Ahora mismo está cerrada y no hay otra abierta más barata cerca."
        case nil: break
        }
        return text
    }

    static func favorites(_ stations: [WidgetSnapshot.Station], fuel: String) -> String {
        guard let best = stations.first else {
            return "Aún no tienes favoritas con \(fuel). Guárdalas en la app con el corazón."
        }
        var text = "Tu favorita más barata de \(fuel) es \(Format.placeName(best.name)), en \(best.town): \(Format.price(best.price))."
        let others = stations.dropFirst().prefix(2)
        if !others.isEmpty {
            text += " Después: " + others.map { "\(Format.placeName($0.name)) a \(Format.price($0.price))" }.joined(separator: ", ") + "."
        }
        return text
    }
}

struct CheapestStationIntent: AppIntent {
    static var title: LocalizedStringResource = "Gasolinera más barata cerca"
    static var description = IntentDescription("Dice cuál es la gasolinera más barata, y abierta, cerca de tu última ubicación.")

    @Parameter(title: "Combustible")
    var fuel: FuelType?

    func perform() async throws -> some IntentResult & ProvidesDialog {
        switch await SiriLookup.cheapest(fuel: fuel) {
        case .noLocation: return .result(dialog: "\(SiriAnswer.noLocation)")
        case let .nothing(fuel, radius): return .result(dialog: "\(SiriAnswer.nothing(fuel: fuel, radiusKm: radius))")
        case let .found(found): return .result(dialog: "\(SiriAnswer.cheapest(found))")
        }
    }
}

struct NavigateToCheapestIntent: AppIntent {
    static var title: LocalizedStringResource = "Ir a la gasolinera más barata"
    static var description = IntentDescription("Abre tu aplicación de navegación con la gasolinera más barata cerca como destino.")

    @Parameter(title: "Combustible")
    var fuel: FuelType?

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog & OpensIntent {
        switch await SiriLookup.cheapest(fuel: fuel) {
        case .noLocation:
            return .result(opensIntent: OpenURLIntent(URL(string: "tugasolinera://")!), dialog: "\(SiriAnswer.noLocation)")
        case let .nothing(fuel, radius):
            return .result(opensIntent: OpenURLIntent(URL(string: "tugasolinera://")!),
                           dialog: "\(SiriAnswer.nothing(fuel: fuel, radiusKm: radius))")
        case let .found(found):
            let preferred = UserDefaults.standard.string(forKey: SettingsKey.navigationApp) ?? ""
            let app = NavigationApp.installed.first { $0.rawValue == preferred } ?? .appleMaps
            guard let url = app.directionsURL(to: found.station.coordinate) else {
                return .result(opensIntent: OpenURLIntent(DeepLink.station(found.station.id)), dialog: "\(SiriAnswer.cheapest(found))")
            }
            let name = Format.placeName(found.station.rotulo)
            return .result(opensIntent: OpenURLIntent(url),
                           dialog: "Te llevo a \(name), a \(Format.price(found.price)), con \(app.rawValue).")
        }
    }
}

struct FavoritesPricesIntent: AppIntent {
    static var title: LocalizedStringResource = "Precio de mis favoritas"
    static var description = IntentDescription("Dice los precios de tus gasolineras favoritas.")

    @Parameter(title: "Combustible")
    var fuel: FuelType?

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let snapshot = WidgetSnapshot.load() else {
            return .result(dialog: "Abre Tu Gasolinera una vez para guardar tus favoritas.")
        }
        let name = fuel?.rawValue ?? snapshot.fuel
        let favorites = snapshot.favorites(for: name).sorted { $0.price < $1.price }
        return .result(dialog: "\(SiriAnswer.favorites(favorites, fuel: FuelType(rawValue: name)?.displayName ?? name))")
    }
}

struct GasolineraShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CheapestStationIntent(),
            phrases: [
                "Gasolinera más barata en \(.applicationName)",
                "Dime la gasolinera más barata en \(.applicationName)",
                "Busca la gasolinera más barata con \(.applicationName)",
                "Dónde repostar con \(.applicationName)",
                "Gasolina barata en \(.applicationName)",
                "Pregunta a \(.applicationName) dónde repostar",
                "\(.applicationName) gasolinera más barata",
                "Busca \(\.$fuel) barata en \(.applicationName)",
                "\(\.$fuel) más barato en \(.applicationName)"
            ],
            shortTitle: "Más barata cerca",
            systemImageName: "fuelpump.fill"
        )
        AppShortcut(
            intent: NavigateToCheapestIntent(),
            phrases: [
                "Llévame a la gasolinera más barata con \(.applicationName)",
                "Navega a la gasolinera más barata con \(.applicationName)",
                "Ir a repostar con \(.applicationName)",
                "Llévame a repostar con \(.applicationName)",
                "Llévame a \(\.$fuel) barato con \(.applicationName)"
            ],
            shortTitle: "Ir a la más barata",
            systemImageName: "arrow.triangle.turn.up.right.diamond.fill"
        )
        AppShortcut(
            intent: FavoritesPricesIntent(),
            phrases: [
                "Mis gasolineras favoritas en \(.applicationName)",
                "Precio de mis favoritas en \(.applicationName)",
                "Cómo están mis favoritas en \(.applicationName)",
                "Precio de mis gasolineras en \(.applicationName)"
            ],
            shortTitle: "Mis favoritas",
            systemImageName: "heart.fill"
        )
    }
}
