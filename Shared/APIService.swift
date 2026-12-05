import Foundation

final class APIService {
    static let shared = APIService()
    private init() {}

    private let baseURL = "https://energia.serviciosmin.gob.es/ServiciosRESTCarburantes/PreciosCarburantes/EstacionesTerrestres/"

    /// Listado nacional completo
    func fetchGasolineras() async throws -> [Gasolinera] {
        try await fetch(baseURL)
    }

    /// Varias provincias en paralelo: mucho más ligero que el listado nacional
    func fetchGasolineras(provinces: [String]) async throws -> [Gasolinera] {
        try await withThrowingTaskGroup(of: [Gasolinera].self) { group in
            for id in provinces {
                group.addTask { try await self.fetch(self.baseURL + "FiltroProvincia/" + id) }
            }
            return try await group.reduce(into: []) { $0 += $1 }
        }
    }

    /// Precios actuales de un municipio
    func fetchGasolineras(municipality id: String) async throws -> [Gasolinera] {
        try await fetch(baseURL + "FiltroMunicipio/" + id)
    }

    /// Precio de un combustible en cada gasolinera de un municipio un día concreto (dd-MM-yyyy)
    func fetchHistoricPrices(day: String, municipality: String, product: String) async throws -> [String: Double] {
        let url = "https://energia.serviciosmin.gob.es/ServiciosRESTCarburantes/PreciosCarburantes/EstacionesTerrestresHist/FiltroMunicipioProducto/\(day)/\(municipality)/\(product)"
        struct Response: Decodable {
            struct Row: Decodable { let IDEESS: String; let PrecioProducto: String? }
            let ListaEESSPrecio: [Row]
        }
        let response = try JSONDecoder().decode(Response.self, from: try await data(from: url))
        return response.ListaEESSPrecio.reduce(into: [:]) { result, row in
            result[row.IDEESS] = row.PrecioProducto.flatMap { Double($0.replacingOccurrences(of: ",", with: ".")) }
        }
    }

    private func fetch(_ urlString: String) async throws -> [Gasolinera] {
        let respuestaAPI = try JSONDecoder().decode(RespuestaAPI.self, from: try await data(from: urlString))
        // Un listado vacío no debe sustituir a los datos guardados
        guard !respuestaAPI.listaEESSPrecio.isEmpty else {
            throw URLError(.zeroByteResource)
        }
        return respuestaAPI.listaEESSPrecio
    }

    private func data(from urlString: String) async throws -> Data {
        guard let url = URL(string: urlString) else {
            throw URLError(.badURL)
        }

        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 60)
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await URLSession.shared.data(for: request)

        // Verificar código de respuesta HTTP
        if let httpResponse = response as? HTTPURLResponse {
            guard (200...299).contains(httpResponse.statusCode) else {
                throw URLError(.badServerResponse)
            }
        }

        return data
    }
}
