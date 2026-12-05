import XCTest
import MapKit
@testable import EstacionesDeServicio
import CoreLocation

private func station(_ id: String, lat: Double = 40.4, lon: Double = -3.7, price: Double? = 1.5,
                     glp: Double? = nil, town: String = "Málaga", distance: Double? = nil) -> Gasolinera {
    Gasolinera(id: id, rotulo: "REPSOL", direccion: "Calle 1", localidad: town, provincia: town, horario: "L-D: 24H",
               precioGasolina95: price, precioGasolina98: nil, precioGasoleoA: nil, precioGasoleoPremium: nil,
               precioGLP: glp, precioGNC: nil, precioGNL: nil, precioHidrogeno: nil, precioBioetanol: nil,
               precioBiodiesel: nil, precioEsterMetilico: nil, longitud: lon, latitud: lat, distancia: distance)
}

final class DecodingTests: XCTestCase {
    private func decode(_ extra: String) throws -> Gasolinera {
        let json = "{\"IDEESS\":\"1\",\"Rótulo\":\"R\",\"Dirección\":\"D\",\"Localidad\":\"L\",\"Provincia\":\"P\",\"Horario\":\"H\"\(extra)}"
        return try JSONDecoder().decode(Gasolinera.self, from: Data(json.utf8))
    }

    func testGLPUsesCurrentKeyAndFallsBack() throws {
        let current = "\"Precio Gases licuados del petróleo\":\"0,999\""
        XCTAssertEqual(try decode(",\(current)").precioGLP, 0.999)
        XCTAssertEqual(try decode(",\"Precio GLP\":\"0,888\"").precioGLP, 0.888)
        XCTAssertEqual(try decode(",\(current),\"Precio GLP\":\"0,888\"").precioGLP, 0.999)
        XCTAssertNil(try decode("").precioGLP)
    }
}

final class StationStoreTests: XCTestCase {
    func testSaveAndLoadKeepsData() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = StationStore(directory: directory)
        let empty = await store.load()
        XCTAssertNil(empty)

        try await store.save([station("1", glp: 0.9)])
        let loaded = await store.load()
        XCTAssertEqual(loaded?.stations.first?.id, "1")
        XCTAssertEqual(loaded?.stations.first?.precioGLP, 0.9)
        XCTAssertEqual(loaded?.stations.first?.latitud, 40.4)
    }
}

final class ClusterEngineTests: XCTestCase {
    private let stations = (0..<200).map { station("\($0)", lat: 37 + Double($0 % 20) * 0.3, lon: -6 + Double($0 / 20) * 0.7) }

    private func region(_ span: Double, lat: Double = 40, lon: Double = -3) -> MKCoordinateRegion {
        MKCoordinateRegion(center: .init(latitude: lat, longitude: lon), span: .init(latitudeDelta: span, longitudeDelta: span))
    }

    func testZoomedOutKeepsEveryStationInFewerMarkers() {
        let clusters = ClusterEngine.clusters(for: stations, fuel: .gasolina95, region: region(30))
        XCTAssertEqual(clusters.reduce(0) { $0 + $1.count }, stations.count)
        XCTAssertLessThan(clusters.count, 30)
        XCTAssertEqual(Set(clusters.map(\.id)).count, clusters.count)
    }

    func testZoomedInShowsIndividualStations() {
        let clusters = ClusterEngine.clusters(for: stations, fuel: .gasolina95, region: region(0.02, lat: 37, lon: -6))
        XCTAssertEqual(clusters.map(\.count), [1])
    }

    func testIgnoresStationsWithoutFuel() {
        XCTAssertTrue(ClusterEngine.clusters(for: stations, fuel: .hidrogeno, region: region(30)).isEmpty)
    }
}

final class OpeningHoursTests: XCTestCase {
    private let madrid = TimeZone(identifier: "Europe/Madrid")!

    /// Diciembre de 2026: el día 7 es lunes
    private func open(_ schedule: String, day: Int, _ hour: Int, _ minute: Int = 0) -> Bool? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = madrid
        let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
        return OpeningHours.isOpen(schedule, at: date, timeZone: madrid)
    }

    func testAlwaysOpen() { XCTAssertEqual(open("L-D: 24H", day: 7, 3), true) }

    func testRangesAndSplitShifts() {
        let schedule = "L-V: 07:00-14:00 y 16:00-20:00; S: 08:00-14:00"
        XCTAssertEqual(open(schedule, day: 7, 8), true)
        XCTAssertEqual(open(schedule, day: 7, 15), false)
        XCTAssertEqual(open(schedule, day: 12, 9), true)   // sábado
        XCTAssertEqual(open(schedule, day: 13, 9), false)  // domingo
    }

    func testOvernight() {
        XCTAssertEqual(open("L-D: 22:00-06:00", day: 8, 2), true)
        XCTAssertEqual(open("L-D: 22:00-06:00", day: 8, 12), false)
        XCTAssertEqual(open("L-D: 06:00-00:00", day: 8, 23, 59), true)
    }

    func testUnknownSchedules() {
        XCTAssertNil(open("L: 24H", day: 8, 12))
        XCTAssertNil(open("consultar", day: 8, 12))
        XCTAssertNil(open("", day: 8, 12))
    }
}

final class SearchAndCostTests: XCTestCase {
    func testSearchIgnoresAccentsAndSortsByDistance() {
        let result = StationSearch.search([station("lejos", distance: 900), station("cerca", distance: 100),
                                           station("otra", town: "Sevilla")], terms: ["malaga", "repsol"])
        XCTAssertEqual(result.map(\.id), ["cerca", "lejos"])
    }

    func testRealCostIncludesRoundTrip() {
        // 10 km en línea recta: 26 km de ida y vuelta, 2 litros a 7,69 L/100 km aprox.
        let cost = RefuelCost.total(price: 1.5, liters: 50, distanceMeters: 10_000, consumption: 10)
        XCTAssertEqual(cost, 1.5 * 52.6, accuracy: 0.001)
    }

    func testNearestProvinces() {
        let madrid = CLLocationCoordinate2D(latitude: 40.4168, longitude: -3.7038)
        XCTAssertEqual(ProvinceIndex.nearest(to: madrid).first, "28")
    }
}

final class NewFuelTests: XCTestCase {
    func testDecodesNewFuelsAndIdentifiers() throws {
        let json = """
        {"IDEESS":"1","Rótulo":"R","Dirección":"D","Localidad":"L","Provincia":"P","Horario":"H",
         "Precio Diésel Renovable":"1,500","Precio Adblue":"0,900","Precio Gasoleo B":"1,100",
         "Precio Gasolina 95 E5 Premium":"1,700","IDMunicipio":"4354","IDProvincia":"28"}
        """
        let s = try JSONDecoder().decode(Gasolinera.self, from: Data(json.utf8))
        XCTAssertEqual(s.price(for: .dieselRenovable), 1.5)
        XCTAssertEqual(s.price(for: .adblue), 0.9)
        XCTAssertEqual(s.price(for: .gasoleoB), 1.1)
        XCTAssertEqual(s.price(for: .gasolina95Premium), 1.7)
        XCTAssertEqual(s.municipioID, "4354")
        XCTAssertEqual(s.provinciaID, "28")
    }
}

final class RouteMatcherTests: XCTestCase {
    private let path = [CLLocationCoordinate2D(latitude: 40, longitude: -4), CLLocationCoordinate2D(latitude: 40, longitude: -3)]

    func testKeepsOnlyStationsNearTheRouteInTravelOrder() {
        let stations = [station("fin", lat: 40.005, lon: -3.1), station("inicio", lat: 39.995, lon: -3.9),
                        station("lejos", lat: 40.2, lon: -3.5), station("pasado", lat: 40, lon: -2.8),
                        station("sin precio", lat: 40, lon: -3.5, price: nil)]
        let stops = RouteMatcher.stops(along: path, stations: stations, fuel: .gasolina95, maxOffset: 2000)
        XCTAssertEqual(stops.map(\.id), ["inicio", "fin"])
        XCTAssertEqual(stops[0].offset, 556, accuracy: 10)
        XCTAssertEqual(stops[0].along, 8518, accuracy: 100)
    }

    func testEmptyRoute() {
        XCTAssertTrue(RouteMatcher.stops(along: [], stations: [station("1")], fuel: .gasolina95, maxOffset: 2000).isEmpty)
    }
}

final class RoutePlannerTests: XCTestCase {
    private func stop(_ id: String, km: Double, price: Double) -> RouteStop {
        RouteStop(station: station(id, price: price), price: price, offset: 100, along: km * 1000)
    }

    func testStretchCountAdaptsToTripLength() {
        XCTAssertEqual(RoutePlanner.stretchCount(length: 10_000), 1)
        XCTAssertEqual(RoutePlanner.stretchCount(length: 60_000), 2)
        XCTAssertEqual(RoutePlanner.stretchCount(length: 160_000), 3)
        XCTAssertEqual(RoutePlanner.stretchCount(length: 360_000), 7)
        XCTAssertEqual(RoutePlanner.stretchCount(length: 1_000_000), 8)
    }

    func testStretchTiersOnlyWhenDifferenceMatters() {
        let stops = [stop("a", km: 10, price: 1.40), stop("b", km: 90, price: 1.55), stop("c", km: 150, price: 1.45)]
        let result = RoutePlanner.stretches(length: 165_000, stops: stops) { $0.price }
        XCTAssertEqual(result.map(\.tier), [.cheap, .expensive, .medium])
        XCTAssertEqual(result.map { $0.best?.id }, ["a", "b", "c"])
        let flat = RoutePlanner.stretches(length: 165_000, stops: [stop("a", km: 10, price: 1.40), stop("b", km: 90, price: 1.41)]) { $0.price }
        XCTAssertEqual(flat.map(\.tier), [.similar, .similar, .empty])
    }

    func testPlanStopsWithinRangeAndRepeatsOnLongTrips() {
        let stops = [stop("cerca", km: 20, price: 1.50), stop("barata", km: 150, price: 1.30), stop("lejos", km: 190, price: 1.10),
                     stop("media", km: 400, price: 1.35), stop("final", km: 600, price: 1.40)]
        let plan = RoutePlanner.plan(length: 700_000, stops: stops, currentRange: 180_000, fullRange: 300_000) { $0.price }
        XCTAssertEqual(plan.stops.map(\.id), ["barata", "media", "final"])
        XCTAssertNil(plan.gapAt)
    }

    func testPlanWithoutStopsOrWithGap() {
        let enough = RoutePlanner.plan(length: 100_000, stops: [], currentRange: 200_000, fullRange: 400_000) { $0.price }
        XCTAssertTrue(enough.stops.isEmpty)
        XCTAssertNil(enough.gapAt)
        let gap = RoutePlanner.plan(length: 300_000, stops: [stop("tarde", km: 200, price: 1.3)],
                                    currentRange: 100_000, fullRange: 400_000) { $0.price }
        XCTAssertEqual(gap.gapAt, 90_000)
    }

    func testNavigationLinksKeepDestination() throws {
        let a = CLLocationCoordinate2D(latitude: 40, longitude: -3), b = CLLocationCoordinate2D(latitude: 39, longitude: -1)
        let apple = try XCTUnwrap(StopNavigation.appleMaps.url(origin: nil, stop: a, destination: b)?.absoluteString)
        XCTAssertTrue(apple.contains("waypoint=40.0,-3.0") && apple.contains("destination=39.0,-1.0"))
        XCTAssertFalse(apple.contains("source="))
        XCTAssertFalse(apple.contains("avoid="))
        let free = try XCTUnwrap(StopNavigation.appleMaps.url(origin: nil, stop: a, destination: b, avoidTolls: true))
        XCTAssertTrue(free.absoluteString.contains("avoid=tolls"))
        let google = try XCTUnwrap(StopNavigation.googleMaps.url(origin: b, stop: a, destination: b)?.absoluteString)
        XCTAssertTrue(google.contains("waypoints=40.0,-3.0") && google.contains("origin=39.0,-1.0"))
    }
}

final class CarTypeTests: XCTestCase {
    func testPresetsAreRecognisedAndValidManualEntries() {
        for type in CarType.allCases {
            XCTAssertEqual(CarType.matching(liters: type.liters, consumption: type.consumption), type)
            XCTAssertTrue(CarType.litersRange.contains(type.liters))
            XCTAssertTrue(CarType.consumptionRange.contains(type.consumption))
        }
        XCTAssertNil(CarType.matching(liters: 47, consumption: 6))
        XCTAssertEqual(CarType.parse("6,3", in: CarType.consumptionRange), 6.3)
        XCTAssertEqual(CarType.parse("47", in: CarType.litersRange), 47)
        XCTAssertNil(CarType.parse("900", in: CarType.litersRange))
        XCTAssertNil(CarType.parse("abc", in: CarType.litersRange))
    }
}

final class AlertAndWidgetTests: XCTestCase {
    func testDetectsOnlyMeaningfulDrops() {
        let drops = PriceDrop.detect(previous: ["a": 1.50, "b": 1.50, "c": 1.50],
                                     current: ["a": 1.45, "b": 1.499, "c": 1.60, "nueva": 1.0])
        XCTAssertEqual(drops.map(\.stationID), ["a"])
    }

    func testSmallDropsAccumulateUntilThreshold() {
        var baseline = ["a": 1.50]
        var drops = PriceDrop.detect(previous: baseline, current: ["a": 1.48], threshold: 0.05)
        XCTAssertTrue(drops.isEmpty)
        baseline = PriceDrop.baseline(previous: baseline, current: ["a": 1.48], drops: drops)
        drops = PriceDrop.detect(previous: baseline, current: ["a": 1.45], threshold: 0.05)
        XCTAssertEqual(drops.map(\.stationID), ["a"])
        XCTAssertEqual(PriceDrop.baseline(previous: baseline, current: ["a": 1.45], drops: drops), ["a": 1.45])
    }

    func testCheapestRankingRespectsRadius() {
        let origin = CLLocationCoordinate2D(latitude: 40.4, longitude: -3.7)
        let result = CheapestFinder.ranked([station("cara", price: 1.6), station("barata", lat: 40.41, price: 1.4),
                                            station("fuera", lat: 41, price: 1.0)],
                                           fuel: .gasolina95, from: origin, radiusKm: 5)
        XCTAssertEqual(result.map(\.id), ["barata", "cara"])
    }

    func testDeepLinkRoundTrip() {
        XCTAssertEqual(DeepLink.stationID(from: DeepLink.station("4450")), "4450")
        XCTAssertNil(DeepLink.stationID(from: URL(string: "https://example.com/4450")!))
    }

    func testWidgetSnapshotPersists() {
        let defaults = UserDefaults(suiteName: "tests.\(UUID().uuidString)")!
        let snapshot = WidgetSnapshot.sample
        snapshot.save(to: defaults)
        XCTAssertTrue(snapshot.hasSameContent(as: WidgetSnapshot.load(from: defaults)))
    }
}
