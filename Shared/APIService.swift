import Foundation

/// El Ministerio responde correctamente pero sin ninguna gasolinera
enum APIError: LocalizedError {
    case sinPrecios

    var errorDescription: String? {
        "El Ministerio no está publicando precios ahora mismo. Inténtalo de nuevo más tarde."
    }
}

final class APIService: Sendable {
    static let shared = APIService()
    private init() {}

    private let baseURL = "https://energia.serviciosmin.gob.es/ServiciosRESTCarburantes/PreciosCarburantes/EstacionesTerrestres/"

    /// Listado nacional completo
    func fetchGasolineras() async throws -> [Gasolinera] {
        try await fetch(baseURL)
    }

    /// Último día publicado en el histórico, para cuando el listado actual llega vacío.
    /// Devuelve `nil` si no hay ningún día más reciente que los precios que ya se tienen.
    func fetchLastPublished(newerThan have: Date?) async throws -> (stations: [Gasolinera], date: Date)? {
        for day in Self.previousDays(from: Date()) {
            if let have, have >= day.start { return nil }
            do {
                let url = "https://energia.serviciosmin.gob.es/ServiciosRESTCarburantes/PreciosCarburantes/EstacionesTerrestresHist/\(day.path)"
                return (try await fetch(url), day.noon)
            } catch APIError.sinPrecios {
                continue
            }
        }
        throw APIError.sinPrecios
    }

    /// Precios de unas provincias: los actuales y, si llegan vacíos, los del último día publicado.
    /// Pesa mucho menos que toda España, así que sirve para enseñar algo enseguida.
    func fetchArea(provinces: [String]) async throws -> (stations: [Gasolinera], date: Date) {
        do {
            return (try await fetchGasolineras(provinces: provinces), Date())
        } catch APIError.sinPrecios {
            for day in Self.previousDays(from: Date()) {
                let results = await concurrentResults(provinces) { id in
                    try await self.fetch("https://energia.serviciosmin.gob.es/ServiciosRESTCarburantes/PreciosCarburantes/EstacionesTerrestresHist/FiltroProvincia/\(day.path)/\(id)")
                }
                do {
                    return (try results.flatMap { try $0.get() }, day.noon)
                } catch APIError.sinPrecios {
                    continue
                }
            }
            throw APIError.sinPrecios
        }
    }

    /// Los siete días anteriores, del más reciente al más antiguo, en horario peninsular
    static func previousDays(from now: Date) -> [(path: String, start: Date, noon: Date)] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Madrid")!
        let today = calendar.startOfDay(for: now)
        return (1...7).compactMap { back in
            guard let start = calendar.date(byAdding: .day, value: -back, to: today),
                  let noon = calendar.date(byAdding: .hour, value: 12, to: start) else { return nil }
            let parts = calendar.dateComponents([.day, .month, .year], from: start)
            return (String(format: "%02d-%02d-%04d", parts.day!, parts.month!, parts.year!), start, noon)
        }
    }

    /// Varias provincias en paralelo: mucho más ligero que el listado nacional
    func fetchGasolineras(provinces: [String]) async throws -> [Gasolinera] {
        let results = await concurrentResults(provinces) { id in
            try await self.fetch(self.baseURL + "FiltroProvincia/" + id)
        }
        return try results.flatMap { try $0.get() }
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
            throw APIError.sinPrecios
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

/// Ejecuta las operaciones a la vez y devuelve los resultados en el mismo orden.
/// No usa `TaskGroup`: en iOS 27.2 abortaba la app con "Pure virtual function called".
func concurrentResults<Input: Sendable, Output: Sendable>(
    _ inputs: [Input],
    _ operation: @escaping @Sendable (Input) async throws -> Output
) async -> [Result<Output, Error>] {
    let tasks = inputs.map { input in Task { try await operation(input) } }
    return await withTaskCancellationHandler {
        var results: [Result<Output, Error>] = []
        for task in tasks { results.append(await task.result) }
        return results
    } onCancel: {
        tasks.forEach { $0.cancel() }
    }
}
