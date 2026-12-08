import Foundation
import CoreLocation

/// Tramo del viaje y la gasolinera que más compensa en él
struct RouteStretch: Identifiable {
    enum Tier { case cheap, medium, expensive, similar, empty }

    let id: Int
    /// Metros desde el origen
    let start: Double
    let end: Double
    let best: RouteStop?
    var tier: Tier
}

/// Hasta dónde se puede llegar, en metros desde el origen
struct FuelReach: Equatable {
    enum Status { case fine, tight, out }

    /// Último punto al que se llega conservando el margen
    let comfortable: Double
    /// Último punto al que se llega apurando el depósito
    let limit: Double

    func status(at along: Double) -> Status {
        along > limit ? .out : (along > comfortable ? .tight : .fine)
    }
}

struct FuelPlan {
    var stops: [RouteStop] = []
    /// Kilómetro (en metros) a partir del cual no hay ninguna gasolinera al alcance
    var gapAt: Double?
    /// Hacen falta más paradas de las que se proponen
    var truncated = false
}

enum RoutePlanner {
    /// Margen para no apurar el depósito
    static let safety = 0.9
    /// Más paradas que estas no se proponen
    static let maxPlanStops = 12
    /// Diferencias menores no merecen pintar un tramo de otro color
    static let similarSpread = 0.02

    /// Los viajes cortos no se trocean y los largos nunca pasan de 8 tramos
    static func stretchCount(length: Double) -> Int {
        length < 25_000 ? 1 : min(8, max(2, Int((length / 55_000).rounded())))
    }

    static func stretches(length: Double, stops: [RouteStop], cost: (RouteStop) -> Double) -> [RouteStretch] {
        guard length > 0 else { return [] }
        let count = stretchCount(length: length)
        var result = (0..<count).map { index -> RouteStretch in
            let start = length * Double(index) / Double(count)
            let end = length * Double(index + 1) / Double(count)
            let inside = stops.filter { $0.along >= start && ($0.along < end || index == count - 1) }
            let best = inside.min { cost($0) < cost($1) }
            return RouteStretch(id: index, start: start, end: end, best: best, tier: best == nil ? .empty : .similar)
        }
        let prices = result.compactMap(\.best?.price)
        guard count > 1, let low = prices.min(), let high = prices.max(), high - low >= similarSpread else { return result }
        // El rojo se reserva para lo claramente caro dentro de este viaje
        let cheapLimit = low + max(similarSpread, (high - low) * 0.2)
        let expensiveLimit = low + max(0.08, (high - low) * 0.6)
        for index in result.indices {
            guard let price = result[index].best?.price else { continue }
            result[index].tier = price <= cheapLimit ? .cheap : (price >= expensiveLimit ? .expensive : .medium)
        }
        return result
    }

    /// Paradas que faltan para completar el viaje, además de las ya elegidas: dentro de lo que se alcanza,
    /// la que menos cuesta de las que no obligan a parar más veces. Tras cada una se llena.
    static func plan(length: Double, stops: [RouteStop], chosen: [RouteStop] = [], currentRange: Double, fullRange: Double,
                     cost: (RouteStop) -> Double) -> FuelPlan {
        var plan = FuelPlan()
        var position = 0.0
        var available = currentRange * safety
        for target in chosen.map(\.along).sorted() + [length] {
            let after = stopsNeeded(after: stops, to: target, range: fullRange * safety)
            while target - position > available && plan.stops.count < maxPlanStops {
                var reachable = stops.filter { $0.along > position && $0.along <= position + available }
                let fewest = reachable.compactMap { after[$0.id] }.min()
                if let fewest { reachable = reachable.filter { after[$0.id] == fewest } }
                // Con el depósito casi lleno no tiene sentido parar enseguida: antes se gasta un 35 %
                let minimum = position + max(0, available - fullRange * safety * 0.65)
                let later = reachable.filter { $0.along >= minimum }
                guard let next = (later.isEmpty ? reachable : later).min(by: {
                    let a = cost($0), b = cost($1)
                    return a != b ? a < b : $0.along > $1.along
                }) else {
                    // Se anota el primer hueco y se sigue desde la siguiente parada elegida
                    plan.gapAt = plan.gapAt ?? position + available
                    break
                }
                plan.stops.append(next)
                position = next.along
                available = fullRange * safety
            }
            if plan.stops.count == maxPlanStops && target - position > available { plan.truncated = true }
            position = target
            available = fullRange * safety
        }
        return plan
    }

    /// Cuántas paradas más hacen falta, como mínimo, para llegar a `target` después de llenar en cada gasolinera.
    /// No aparecen las que no permiten llegar
    private static func stopsNeeded(after stops: [RouteStop], to target: Double, range: Double) -> [String: Int] {
        let ahead = stops.filter { $0.along < target }.sorted { $0.along < $1.along }
        var needed: [String: Int] = [:]
        // La más adelantada que queda al alcance es siempre la que menos paradas deja por delante
        var farthest = ahead.count - 1
        for index in ahead.indices.reversed() {
            let stop = ahead[index]
            if target - stop.along <= range {
                needed[stop.id] = 0
                continue
            }
            while farthest > index && ahead[farthest].along - stop.along > range { farthest -= 1 }
            if farthest > index, let rest = needed[ahead[farthest].id] { needed[stop.id] = rest + 1 }
        }
        return needed
    }

    /// Lo que la app propone, en el orden en que conviene comprobarlo por carretera: lo que el usuario está
    /// mirando, el plan, lo que ha elegido y las primeras de la lista. La mejor de cada tramo se comprueba
    /// al abrirlo, para no gastar consultas en lo que quizá no se mire
    static func toCheck(chosen: [RouteStop], focused: RouteStop?, plan: [RouteStop], cheapest: [RouteStop]) -> [RouteStop] {
        var seen = Set<String>()
        return ([focused].compactMap { $0 } + plan + chosen + cheapest.prefix(3))
            .filter { seen.insert($0.id).inserted }
    }

    /// Alcance al ir hacia un punto, llenando en las paradas elegidas que quedan antes
    static func reach(before along: Double, stops: [RouteStop], currentRange: Double, fullRange: Double) -> FuelReach {
        var position = 0.0
        var range = currentRange
        for next in stops.map(\.along).sorted() where next < along {
            // A una parada a la que no se llega no se puede repostar
            if next - position > range { break }
            position = next
            range = fullRange
        }
        return FuelReach(comfortable: position + range * safety, limit: position + range)
    }

    /// Punto (en metros) donde se agota el margen parando solo en las gasolineras dadas, llenando en cada una
    static func shortfall(length: Double, stops: [RouteStop], currentRange: Double, fullRange: Double) -> Double? {
        var position = 0.0
        var available = currentRange * safety
        for next in stops.map(\.along).sorted() + [length] {
            if next - position > available { return position + available }
            position = next
            available = fullRange * safety
        }
        return nil
    }

    /// Hora a la que se pasa por un punto de la ruta, suponiendo un ritmo constante
    static func arrival(along: Double, length: Double, travelTime: TimeInterval, departure: Date = Date()) -> Date {
        guard length > 0 else { return departure }
        return departure.addingTimeInterval(travelTime * min(max(along / length, 0), 1))
    }

    /// Las gasolineras que no se sabe que estén cerradas al llegar; son las que se recomiendan
    static func open(_ stops: [RouteStop], length: Double, travelTime: TimeInterval, departure: Date = Date()) -> [RouteStop] {
        stops.filter {
            $0.station.isOpen(at: arrival(along: $0.along, length: length, travelTime: travelTime, departure: departure)) != false
        }
    }

    /// Ahorro frente al precio medio de la ruta, descontando el desvío
    static func saving(_ stop: RouteStop, average: Double, liters: Double, consumption: Double,
                       roadMeters: Double? = nil) -> Double {
        let detour = RefuelCost.total(price: stop.price, liters: 0, distanceMeters: stop.offset,
                                      consumption: consumption, roadMeters: roadMeters)
        return (average - stop.price) * liters - detour
    }
}

/// Trazado de una ruta con la distancia acumulada en cada punto
struct RoutePath {
    let points: [CLLocationCoordinate2D]
    private let distances: [Double]
    var length: Double { distances.last ?? 0 }

    init(_ points: [CLLocationCoordinate2D]) {
        self.points = points
        var total = 0.0
        var distances: [Double] = points.isEmpty ? [] : [0]
        for (a, b) in zip(points, points.dropFirst()) {
            total += CLLocation(latitude: a.latitude, longitude: a.longitude)
                .distance(from: CLLocation(latitude: b.latitude, longitude: b.longitude))
            distances.append(total)
        }
        self.distances = distances
    }

    func coordinate(at distance: Double) -> CLLocationCoordinate2D? {
        guard let first = points.first else { return nil }
        guard let index = distances.firstIndex(where: { $0 >= distance }) else { return points.last }
        guard index > 0 else { return first }
        let span = distances[index] - distances[index - 1]
        let t = span > 0 ? (distance - distances[index - 1]) / span : 0
        let a = points[index - 1], b = points[index]
        return CLLocationCoordinate2D(latitude: a.latitude + (b.latitude - a.latitude) * t,
                                      longitude: a.longitude + (b.longitude - a.longitude) * t)
    }

    /// Dónde está un punto sobre la ruta: metros recorridos hasta él y distancia a la que queda del trazado.
    /// Con `previous` no se retrocede más de un kilómetro, para no saltar a un tramo que pasa por el mismo sitio.
    func project(_ coordinate: CLLocationCoordinate2D, after previous: Double? = nil) -> (along: Double, offset: Double)? {
        guard points.count > 1 else { return nil }
        let kx = cos(coordinate.latitude * .pi / 180) * 111_195, ky = 111_195.0
        var best: (along: Double, offset: Double)?
        for index in 1..<points.count {
            if let previous, distances[index] < previous - 1_000 { continue }
            let ax = (points[index - 1].longitude - coordinate.longitude) * kx
            let ay = (points[index - 1].latitude - coordinate.latitude) * ky
            let dx = (points[index].longitude - points[index - 1].longitude) * kx
            let dy = (points[index].latitude - points[index - 1].latitude) * ky
            let squared = dx * dx + dy * dy
            let t = squared > 0 ? max(0, min(1, -(ax * dx + ay * dy) / squared)) : 0
            let offset = hypot(ax + t * dx, ay + t * dy)
            if offset < (best?.offset ?? .infinity) {
                best = (distances[index - 1] + t * (distances[index] - distances[index - 1]), offset)
            }
        }
        return best
    }

    func slice(from start: Double, to end: Double) -> [CLLocationCoordinate2D] {
        guard let a = coordinate(at: start), let b = coordinate(at: end) else { return [] }
        return [a] + zip(points, distances).filter { $0.1 > start && $0.1 < end }.map(\.0) + [b]
    }
}
