import Foundation
import CoreLocation

enum CheapestFinder {
    /// Gasolineras con el combustible dentro del radio, de la más barata a la más cara, con la distancia calculada
    static func ranked(_ stations: [Gasolinera], fuel: FuelType, from origin: CLLocationCoordinate2D,
                       radiusKm: Double) -> [Gasolinera] {
        let center = CLLocation(latitude: origin.latitude, longitude: origin.longitude)
        let latitudeMargin = radiusKm / 110
        return stations.compactMap { station -> Gasolinera? in
            guard station.price(for: fuel) != nil, let lat = station.latitud, let lon = station.longitud,
                  abs(lat - origin.latitude) <= latitudeMargin else { return nil }
            var result = station
            result.distancia = center.distance(from: CLLocation(latitude: lat, longitude: lon))
            return (result.distancia ?? .infinity) <= radiusKm * 1000 ? result : nil
        }
        .sorted {
            let a = $0.price(for: fuel)!, b = $1.price(for: fuel)!
            return a != b ? a < b : ($0.distancia ?? 0) < ($1.distancia ?? 0)
        }
    }
}
