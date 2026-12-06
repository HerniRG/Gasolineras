import XCTest
import MapKit
@testable import EstacionesDeServicio
import CoreLocation

private func station(_ id: String, lat: Double = 40.4, lon: Double = -3.7, price: Double? = 1.5,
                     glp: Double? = nil, town: String = "Málaga", distance: Double? = nil, schedule: String = "L-D: 24H") -> Gasolinera {
    Gasolinera(id: id, rotulo: "REPSOL", direccion: "Calle 1", localidad: town, provincia: town, horario: schedule,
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

    func testRealRoadDetourReplacesEstimate() {
        // Con 4 km reales por trayecto, 8 km de ida y vuelta: 0,8 L a 10 L/100 km
        let cost = RefuelCost.total(price: 1.5, liters: 50, distanceMeters: 10_000, consumption: 10, roadMeters: 4_000)
        XCTAssertEqual(cost, 1.5 * 50.8, accuracy: 0.001)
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

    func testArrivalIsProportionalToDistance() {
        let departure = Date(timeIntervalSince1970: 0)
        let half = RoutePlanner.arrival(along: 100_000, length: 200_000, travelTime: 7_200, departure: departure)
        XCTAssertEqual(half.timeIntervalSince(departure), 3_600, accuracy: 0.1)
        let past = RoutePlanner.arrival(along: 300_000, length: 200_000, travelTime: 7_200, departure: departure)
        XCTAssertEqual(past.timeIntervalSince(departure), 7_200, accuracy: 0.1)
    }

    func testClosedOnArrivalIsNotRecommended() {
        // Madrid, lunes 8 de enero de 2024 a las 10:00 (hora local): la que cierra a las 12 está cerrada a las 14
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Madrid")!
        let departure = calendar.date(from: DateComponents(year: 2024, month: 1, day: 8, hour: 10))!
        let early = RouteStop(station: station("temprano", price: 1.4, schedule: "L-D: 06:00-12:00"), price: 1.4, offset: 0, along: 200_000)
        let always = RouteStop(station: station("siempre", price: 1.5), price: 1.5, offset: 0, along: 200_000)
        let kept = RoutePlanner.open([early, always], length: 200_000, travelTime: 4 * 3_600, departure: departure)
        XCTAssertEqual(kept.map(\.id), ["siempre"])
        let soon = RoutePlanner.open([early, always], length: 200_000, travelTime: 3_600, departure: departure)
        XCTAssertEqual(soon.map(\.id), ["temprano", "siempre"])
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
        let apple = try XCTUnwrap(StopNavigation.appleMaps.url(origin: nil, stops: [a], destination: b)?.absoluteString)
        XCTAssertTrue(apple.contains("waypoint=40.0,-3.0") && apple.contains("destination=39.0,-1.0"))
        XCTAssertFalse(apple.contains("source="))
        XCTAssertFalse(apple.contains("avoid="))
        let free = try XCTUnwrap(StopNavigation.appleMaps.url(origin: nil, stops: [a], destination: b, avoidTolls: true))
        XCTAssertTrue(free.absoluteString.contains("avoid=tolls"))
        let google = try XCTUnwrap(StopNavigation.googleMaps.url(origin: b, stops: [a], destination: b)?.absoluteString)
        XCTAssertTrue(google.contains("waypoints=40.0,-3.0") && google.contains("origin=39.0,-1.0"))
    }

    func testSeveralStopsKeepTheirOrder() throws {
        let a = CLLocationCoordinate2D(latitude: 40, longitude: -3), b = CLLocationCoordinate2D(latitude: 39.5, longitude: -2)
        let end = CLLocationCoordinate2D(latitude: 39, longitude: -1)
        let apple = try XCTUnwrap(StopNavigation.appleMaps.url(origin: nil, stops: [a, b], destination: end)?.absoluteString)
        XCTAssertTrue(apple.contains("waypoint=40.0,-3.0&waypoint=39.5,-2.0"))
        let google = try XCTUnwrap(StopNavigation.googleMaps.url(origin: nil, stops: [a, b], destination: end)?.absoluteString)
        XCTAssertTrue(google.contains("waypoints=40.0,-3.0%7C39.5,-2.0"))
        // Waze solo admite un destino: va a la primera parada
        let waze = try XCTUnwrap(StopNavigation.waze.url(origin: nil, stops: [a, b], destination: end)?.absoluteString)
        XCTAssertEqual(waze, "waze://?ll=40.0,-3.0&navigate=yes")
    }

    func testReachGrowsWithEarlierStops() {
        func stop(_ km: Double) -> RouteStop { RouteStop(station: station("\(km)"), price: 1.5, offset: 0, along: km * 1000) }
        func status(_ km: Double, _ stops: [RouteStop]) -> FuelReach.Status {
            RoutePlanner.reach(before: km * 1000, stops: stops, currentRange: 178_000, fullRange: 700_000).status(at: km * 1000)
        }
        XCTAssertEqual(status(100, []), .fine)
        XCTAssertEqual(status(170, []), .tight)
        XCTAssertEqual(status(250, []), .out)
        XCTAssertEqual(status(250, [stop(120)]), .fine)
        // La propia gasolinera, o una posterior, no amplía el alcance hasta ella
        XCTAssertEqual(status(250, [stop(250), stop(300)]), .out)
        // Tampoco una parada a la que no se llega
        XCTAssertEqual(status(300, [stop(250)]), .out)
    }

    func testShortfallWithChosenStops() {
        func stop(_ km: Double) -> RouteStop { RouteStop(station: station("\(km)"), price: 1.5, offset: 0, along: km * 1000) }
        XCTAssertNil(RoutePlanner.shortfall(length: 500_000, stops: [stop(150)], currentRange: 200_000, fullRange: 500_000))
        XCTAssertEqual(RoutePlanner.shortfall(length: 500_000, stops: [stop(300)], currentRange: 200_000, fullRange: 500_000), 180_000)
        XCTAssertEqual(RoutePlanner.shortfall(length: 900_000, stops: [stop(100)], currentRange: 200_000, fullRange: 500_000), 550_000)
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

final class ConcurrentResultsTests: XCTestCase {
    func testKeepsOrderAndSeparatesFailures() async {
        let results = await concurrentResults([30, 10, -1, 20]) { value -> Int in
            guard value >= 0 else { throw URLError(.badURL) }
            try await Task.sleep(nanoseconds: UInt64(value) * 1_000_000)
            return value
        }
        XCTAssertEqual(results.map { try? $0.get() }, [30, 10, nil, 20])
    }

    func testCancellationReachesTheRequests() async {
        let task = Task {
            await concurrentResults([1, 2, 3]) { _ in try await Task.sleep(nanoseconds: 30_000_000_000) }
        }
        task.cancel()
        let results = await task.value
        XCTAssertEqual(results.count, 3)
        XCTAssertTrue(results.allSatisfy { (try? $0.get()) == nil })
    }

    /// Reproduce las condiciones del fallo "Pure virtual function called"
    func testSurvivesManyRepeatedBatches() async {
        for _ in 0..<2000 {
            let results = await concurrentResults([1, 2, 3, 4, 5]) { value -> Int in
                await Task.yield()
                return value
            }
            XCTAssertEqual(results.count, 5)
        }
    }
}

final class PlaceNameTests: XCTestCase {
    func testUppercaseAddressesBecomeReadable() {
        XCTAssertEqual(Format.placeName("CALLE JOSE PAULETE"), "Calle Jose Paulete")
        XCTAssertEqual(Format.placeName("AVENIDA NUESTRA SRA. DE FATIMA, 22"), "Avenida Nuestra Sra. de Fatima, 22")
        XCTAssertEqual(Format.placeName("CARRETERA N-340 KM. 12,5 S/N"), "Carretera N-340 km. 12,5 s/n")
        XCTAssertEqual(Format.placeName("LAS ROZAS DE MADRID"), "Las Rozas de Madrid")
        XCTAssertEqual(Format.placeName("PLAZA ALFONSO XIII"), "Plaza Alfonso XIII")
        XCTAssertEqual(Format.placeName("RIVAS-VACIAMADRID"), "Rivas-Vaciamadrid")
        XCTAssertEqual(Format.placeName("CTRA.M-403 (GETAFE-VILLAVERDE) km 2"), "Ctra. M-403 (Getafe-Villaverde) km 2")
    }

    func testMixedCaseIsKeptAndProvinceNotRepeated() {
        XCTAssertEqual(Format.placeName("Calle de la Y"), "Calle de la Y")
        XCTAssertEqual(station("1", town: "MADRID").ubicacionCompleta, "Calle 1, Madrid")
    }
}

final class WidgetSnapshotTests: XCTestCase {
    func testEachWidgetGetsItsOwnFuel() {
        var snapshot = WidgetSnapshot.sample
        let diesel = WidgetSnapshot.Station(id: "d", name: "DIESEL", town: "Madrid", price: 1.3, distance: 500, municipalityID: nil)
        snapshot.nearbyByFuel = [FuelType.gasoleoA.rawValue: [diesel]]
        XCTAssertEqual(snapshot.nearby(for: nil).first?.id, "1")
        XCTAssertEqual(snapshot.nearby(for: FuelType.gasolina95.rawValue).first?.id, "1")
        XCTAssertEqual(snapshot.nearby(for: FuelType.gasoleoA.rawValue).first?.id, "d")
        XCTAssertTrue(snapshot.nearby(for: FuelType.glp.rawValue).isEmpty)
    }

    func testSnapshotSavedByOlderVersionStillLoads() throws {
        let old = """
        {"fuel":"Gasolina 95","radius":5,"updated":0,"nearby":[],"favorites":[]}
        """
        let snapshot = try JSONDecoder().decode(WidgetSnapshot.self, from: Data(old.utf8))
        XCTAssertNil(snapshot.nearbyByFuel)
    }
}

final class TripProgressTests: XCTestCase {
    /// Ruta recta hacia el este, de unos 20 km, con un punto cada 5 km
    private let path = RoutePath((0...4).map { CLLocationCoordinate2D(latitude: 40, longitude: -3.7 + Double($0) * 0.0587) })

    private func stop(_ id: String, km: Double) -> RouteStop {
        RouteStop(station: station(id), price: 1.5, offset: 0, along: km * 1000)
    }

    private func point(km: Double, north: Double = 0) -> CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: 40 + north / 111_195, longitude: -3.7 + km * 1000 / (cos(40 * .pi / 180) * 111_195))
    }

    func testPositionAlongRoute() throws {
        let position = try XCTUnwrap(path.project(point(km: 8, north: 200)))
        XCTAssertEqual(position.along, 8_000, accuracy: 150)
        XCTAssertEqual(position.offset, 200, accuracy: 30)
    }

    func testNextStopAndRemaining() throws {
        let stops = [stop("a", km: 5), stop("b", km: 12), stop("c", km: 18)]
        let progress = try XCTUnwrap(TripProgress.make(location: point(km: 8), path: path, stops: stops))
        XCTAssertEqual(progress.next?.id, "b")
        XCTAssertEqual(try XCTUnwrap(progress.metersToNext), 4_000, accuracy: 200)
        XCTAssertEqual(progress.stopsAfter, 1)
        XCTAssertEqual(progress.remaining, path.length - 8_000, accuracy: 200)
        XCTAssertFalse(progress.isOffRoute)
    }

    func testJustPassedStopStillCountsBriefly() throws {
        let stops = [stop("a", km: 5), stop("b", km: 12)]
        XCTAssertEqual(TripProgress.make(location: point(km: 5.2), path: path, stops: stops)?.next?.id, "a")
        XCTAssertEqual(TripProgress.make(location: point(km: 5.6), path: path, stops: stops)?.next?.id, "b")
    }

    func testNoStopsLeftAndArrival() throws {
        let progress = try XCTUnwrap(TripProgress.make(location: point(km: 19.9), path: path, stops: [stop("a", km: 5)]))
        XCTAssertNil(progress.next)
        XCTAssertTrue(progress.hasArrived)
    }

    func testOffRouteIsDetected() throws {
        let progress = try XCTUnwrap(TripProgress.make(location: point(km: 8, north: 3_000), path: path, stops: []))
        XCTAssertTrue(progress.isOffRoute)
        XCTAssertFalse(progress.hasArrived)
    }

    func testDoesNotJumpBackwards() throws {
        // Una ruta que vuelve sobre sus pasos: con la posición anterior se queda en el tramo de vuelta
        let there = [point(km: 0), point(km: 10)]
        let loop = RoutePath(there + [point(km: 10, north: 100), point(km: 0, north: 100)])
        let late = try XCTUnwrap(loop.project(point(km: 5, north: 60), after: 12_000))
        XCTAssertGreaterThan(late.along, 10_000)
    }
}

final class DetourTests: XCTestCase {
    func testRoundTripDoublesOneWayTime() {
        let detour = RoadDetour(meters: 2_000, seconds: 240)
        XCTAssertEqual(detour.roundTripSeconds, 480)
        XCTAssertFalse(detour.isNegligible)
        XCTAssertTrue(RoadDetour(meters: 40, seconds: 20).isNegligible)
    }

    func testDurationFormat() {
        XCTAssertEqual(Format.duration(20), "1 min")
        XCTAssertEqual(Format.duration(480), "8 min")
        XCTAssertEqual(Format.duration(3_900), "1 h 05 min")
        XCTAssertEqual(Format.duration(7_200), "2 h 00 min")
    }
}

final class SiriAnswerTests: XCTestCase {
    private func found(open: Bool?) -> SiriLookup.Found {
        SiriLookup.Found(station: station("1", price: 1.299, town: "Madrid", distance: 4_900),
                         fuel: .gasolina95, price: 1.299, isOpen: open)
    }

    func testCheapestAnswerMentionsPriceDistanceAndState() {
        let open = SiriAnswer.cheapest(found(open: true))
        XCTAssertTrue(open.contains("1,299 €"))
        XCTAssertTrue(open.contains("4,9 km"))
        XCTAssertTrue(open.contains("abierta ahora"))
        XCTAssertTrue(SiriAnswer.cheapest(found(open: false)).contains("cerrada"))
        XCTAssertFalse(SiriAnswer.cheapest(found(open: nil)).contains("abierta"))
    }

    func testFavoritesAnswer() {
        let list = [WidgetSnapshot.Station(id: "a", name: "REPSOL", town: "Madrid", price: 1.35, distance: nil, municipalityID: nil),
                    WidgetSnapshot.Station(id: "b", name: "BP", town: "Getafe", price: 1.38, distance: nil, municipalityID: nil)]
        let text = SiriAnswer.favorites(list, fuel: "Gasolina 95")
        XCTAssertTrue(text.contains("Repsol"))
        XCTAssertTrue(text.contains("1,350 €"))
        XCTAssertTrue(text.contains("Después"))
        XCTAssertTrue(SiriAnswer.favorites([], fuel: "Gasolina 95").contains("Aún no tienes favoritas"))
    }

    func testDirectionsLinkUsesChosenApp() {
        let point = CLLocationCoordinate2D(latitude: 40.4, longitude: -3.7)
        XCTAssertEqual(NavigationApp.waze.directionsURL(to: point)?.scheme, "waze")
        XCTAssertEqual(NavigationApp.googleMaps.directionsURL(to: point)?.scheme, "comgooglemaps")
        XCTAssertEqual(NavigationApp.appleMaps.directionsURL(to: point)?.host, "maps.apple.com")
    }
}
