import XCTest
import MapKit
@testable import EstacionesDeServicio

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
