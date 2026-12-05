import Foundation

enum StationSearch {
    /// Busca todas las palabras sin distinguir mayúsculas ni tildes; devuelve primero las más cercanas
    static func search(_ stations: [Gasolinera], terms: [String], limit: Int = 100) -> [Gasolinera] {
        func fold(_ text: String) -> String {
            text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es_ES"))
        }
        let needles = terms.map(fold)
        let matches = stations.filter { station in
            let haystack = fold("\(station.rotulo) \(station.direccion) \(station.localidad) \(station.provincia)")
            return needles.allSatisfy { haystack.contains($0) }
        }
        return Array(matches.sorted { ($0.distancia ?? .infinity) < ($1.distancia ?? .infinity) }.prefix(limit))
    }
}
