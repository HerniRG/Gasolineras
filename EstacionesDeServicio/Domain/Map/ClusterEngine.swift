import Foundation
import MapKit

/// Posición relativa de un precio respecto a los de la zona visible.
enum PriceTier {
    case cheap, medium, expensive
}

struct StationCluster: Identifiable {
    let id: String
    let coordinate: CLLocationCoordinate2D
    let stations: [Gasolinera]
    let minPrice: Double
    let tier: PriceTier

    var count: Int { stations.count }
    var single: Gasolinera? { stations.count == 1 ? stations[0] : nil }

    /// Región que encuadra todas las gasolineras del grupo
    var boundingRegion: MKCoordinateRegion {
        let lats = stations.compactMap(\.latitud)
        let lons = stations.compactMap(\.longitud)
        let minLat = lats.min() ?? coordinate.latitude, maxLat = lats.max() ?? coordinate.latitude
        let minLon = lons.min() ?? coordinate.longitude, maxLon = lons.max() ?? coordinate.longitude
        return MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: (minLat + maxLat) / 2, longitude: (minLon + maxLon) / 2),
            span: MKCoordinateSpan(latitudeDelta: max((maxLat - minLat) * 1.5, 0.01),
                                   longitudeDelta: max((maxLon - minLon) * 1.5, 0.01))
        )
    }
}

/// Agrupa gasolineras según el nivel de zoom usando una rejilla fija sobre el mundo,
/// de modo que los grupos no cambian al desplazar el mapa.
enum ClusterEngine {
    /// Por debajo de esta amplitud (grados de latitud) se muestran todas por separado
    static let individualSpan = 0.035
    private static let columns = 5.0
    private static let maxIndividual = 120
    private static let screenWidth = 400.0
    private static let screenHeight = 600.0
    private static let minSeparation = 60.0

    static func clusters(for stations: [Gasolinera], fuel: FuelType, region: MKCoordinateRegion) -> [StationCluster] {
        let halfLat = region.span.latitudeDelta * 0.65
        let halfLon = region.span.longitudeDelta * 0.65

        var visible: [(station: Gasolinera, lat: Double, lon: Double, price: Double)] = []
        for s in stations {
            guard let lat = s.latitud, let lon = s.longitud, let price = s.price(for: fuel),
                  abs(lat - region.center.latitude) <= halfLat,
                  abs(lon - region.center.longitude) <= halfLon else { continue }
            visible.append((s, lat, lon, price))
        }
        guard !visible.isEmpty else { return [] }

        if region.span.latitudeDelta <= individualSpan && visible.count <= maxIndividual {
            return ranked(visible.map { Group(id: $0.station.id, members: [$0]) })
        }

        // Tamaño de celda en potencias de 2: estable mientras no cambie el nivel de zoom
        let level = (log2(360.0 / (max(region.span.longitudeDelta, 0.0005) / columns))).rounded()
        let lonCell = 360.0 / pow(2.0, level)
        let latCell = lonCell * 0.8

        struct Key: Hashable { let x: Int; let y: Int }
        var grid: [Key: [Item]] = [:]
        for item in visible {
            let key = Key(x: Int((item.lon / lonCell).rounded(.down)), y: Int((item.lat / latCell).rounded(.down)))
            grid[key, default: []].append(item)
        }

        // Une los grupos que se solaparían en pantalla (medidas aproximadas en puntos)
        let cells = grid.map { key, members in Group(id: "c\(Int(level))_\(key.x)_\(key.y)", members: members) }
            .sorted { $0.members.count != $1.members.count ? $0.members.count > $1.members.count : $0.id < $1.id }
        var merged: [Group] = []
        for cell in cells {
            if let index = merged.firstIndex(where: { other in
                let dx = (other.lon - cell.lon) / region.span.longitudeDelta * screenWidth
                let dy = (other.lat - cell.lat) / region.span.latitudeDelta * screenHeight
                return (dx * dx + dy * dy).squareRoot() < minSeparation
            }) {
                merged[index].append(cell.members)
            } else {
                merged.append(cell)
            }
        }
        return ranked(merged)
    }

    private typealias Item = (station: Gasolinera, lat: Double, lon: Double, price: Double)

    private struct Group {
        let id: String
        private(set) var members: [Item]
        private(set) var lat: Double
        private(set) var lon: Double
        private(set) var minPrice: Double

        init(id: String, members: [Item]) {
            self.id = id
            self.members = members
            lat = members.reduce(0) { $0 + $1.lat } / Double(members.count)
            lon = members.reduce(0) { $0 + $1.lon } / Double(members.count)
            minPrice = members.map(\.price).min()!
        }

        mutating func append(_ others: [Item]) {
            self = Group(id: id, members: members + others)
        }
    }

    /// El color compara cada marcador con el resto de marcadores visibles
    private static func ranked(_ groups: [Group]) -> [StationCluster] {
        let sorted = groups.map(\.minPrice).sorted()
        let low = sorted[(sorted.count - 1) / 3]
        let high = sorted[(sorted.count - 1) * 2 / 3]
        return groups.map { group in
            let tier: PriceTier = group.minPrice <= low ? .cheap : (group.minPrice > high ? .expensive : .medium)
            return StationCluster(id: group.members.count == 1 ? group.members[0].station.id : group.id,
                                  coordinate: CLLocationCoordinate2D(latitude: group.lat, longitude: group.lon),
                                  stations: group.members.map(\.station), minPrice: group.minPrice, tier: tier)
        }
    }
}
