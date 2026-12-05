import AppIntents
import CoreLocation

extension FuelType: AppEnum {
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Combustible" }

    static var caseDisplayRepresentations: [FuelType: DisplayRepresentation] {
        [.gasolina95: "Gasolina 95", .gasolina95Premium: "Gasolina 95 Premium", .gasolina98: "Gasolina 98",
         .gasoleoA: "Gasóleo A", .gasoleoPremium: "Gasóleo Premium", .dieselRenovable: "Diésel Renovable",
         .gasoleoB: "Gasóleo B", .glp: "GLP", .gnc: "GNC", .gnl: "GNL", .hidrogeno: "Hidrógeno",
         .bioetanol: "Bioetanol", .biodiesel: "Biodiesel", .esterMetilico: "Éster Metílico", .adblue: "AdBlue"]
    }
}

struct CheapestStationIntent: AppIntent {
    static var title: LocalizedStringResource = "Gasolinera más barata cerca"
    static var description = IntentDescription("Dice cuál es la gasolinera más barata cerca de tu última ubicación.")

    @Parameter(title: "Combustible")
    var fuel: FuelType?

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let defaults = UserDefaults.standard
        guard let latitude = defaults.object(forKey: "lastLatitude") as? Double,
              let longitude = defaults.object(forKey: "lastLongitude") as? Double else {
            return .result(dialog: "Abre Tu Gasolinera y activa la ubicación una vez para poder buscar cerca de ti.")
        }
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

        guard let best = CheapestFinder.ranked(stations, fuel: selected, from: origin, radiusKm: radius).first,
              let price = best.price(for: selected) else {
            return .result(dialog: "No encuentro gasolineras con \(selected.displayName) a menos de \(Int(radius)) kilómetros.")
        }
        let text = "La más barata de \(selected.displayName) es \(best.rotulo), en \(best.direccion), \(best.localidad): \(Format.price(price)), a \(Format.distance(best.distancia ?? 0))."
        return .result(dialog: "\(text)")
    }
}

struct GasolineraShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CheapestStationIntent(),
            phrases: [
                "Gasolinera más barata en \(.applicationName)",
                "Dónde repostar con \(.applicationName)",
                "Busca \(\.$fuel) barata en \(.applicationName)"
            ],
            shortTitle: "Más barata cerca",
            systemImageName: "fuelpump.fill"
        )
    }
}
