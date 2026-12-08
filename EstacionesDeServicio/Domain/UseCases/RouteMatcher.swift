import Foundation
import CoreLocation

struct RouteStop: Identifiable, Sendable {
    let station: Gasolinera
    let price: Double
    /// Metros en línea recta desde la ruta
    let offset: Double
    /// Metros recorridos desde el origen hasta el punto de desvío
    let along: Double
    var id: String { station.id }
}

/// Localiza las gasolineras que quedan cerca de un trazado
enum RouteMatcher {
    /// Distancia en línea recta al trazado para considerar que una gasolinera puede estar en el camino;
    /// después se confirma por carretera
    static let nearRoute = 300.0

    private struct Cell: Hashable { let x: Int; let y: Int }
    private struct Segment { let ax, ay, bx, by, start, length: Double }

    static func stops(along path: [CLLocationCoordinate2D], stations: [Gasolinera],
                      fuel: FuelType, maxOffset: Double) -> [RouteStop] {
        guard path.count > 1 else { return [] }
        let metersPerDegree = 111_195.0
        let scale = cos(path.map(\.latitude).reduce(0, +) / Double(path.count) * .pi / 180)
        func project(_ lat: Double, _ lon: Double) -> (x: Double, y: Double) {
            (lon * metersPerDegree * scale, lat * metersPerDegree)
        }

        // Los tramos se reparten en una rejilla para comparar cada gasolinera solo con los cercanos
        let cellSize = max(maxOffset, 5_000)
        var grid: [Cell: [Segment]] = [:]
        var travelled = 0.0
        var previous = project(path[0].latitude, path[0].longitude)
        for (index, point) in path.enumerated().dropFirst() {
            let current = project(point.latitude, point.longitude)
            let length = hypot(current.x - previous.x, current.y - previous.y)
            if length < 100 && index != path.count - 1 { continue }
            let segment = Segment(ax: previous.x, ay: previous.y, bx: current.x, by: current.y, start: travelled, length: length)
            let xs = Int(((min(previous.x, current.x) - maxOffset) / cellSize).rounded(.down))...Int(((max(previous.x, current.x) + maxOffset) / cellSize).rounded(.down))
            let ys = Int(((min(previous.y, current.y) - maxOffset) / cellSize).rounded(.down))...Int(((max(previous.y, current.y) + maxOffset) / cellSize).rounded(.down))
            for x in xs { for y in ys { grid[Cell(x: x, y: y), default: []].append(segment) } }
            travelled += length
            previous = current
        }

        return stations.compactMap { station -> RouteStop? in
            guard let price = station.price(for: fuel), let lat = station.latitud, let lon = station.longitud else { return nil }
            let p = project(lat, lon)
            let cell = Cell(x: Int((p.x / cellSize).rounded(.down)), y: Int((p.y / cellSize).rounded(.down)))
            guard let candidates = grid[cell] else { return nil }
            var best: (offset: Double, along: Double)?
            for s in candidates {
                let dx = s.bx - s.ax, dy = s.by - s.ay
                let t = s.length > 0 ? max(0, min(1, ((p.x - s.ax) * dx + (p.y - s.ay) * dy) / (s.length * s.length))) : 0
                let offset = hypot(p.x - s.ax - t * dx, p.y - s.ay - t * dy)
                if offset <= maxOffset && offset < (best?.offset ?? .infinity) {
                    best = (offset, s.start + t * s.length)
                }
            }
            return best.map { RouteStop(station: station, price: price, offset: $0.offset, along: $0.along) }
        }
        .sorted { $0.along < $1.along }
    }
}
