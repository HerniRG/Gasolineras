import Foundation

struct PricePoint: Identifiable, Equatable, Sendable {
    let date: Date
    let price: Double
    var id: Date { date }
}

/// Histórico diario de precios. Los días pasados no cambian, así que se guardan en disco.
actor PriceHistoryService {
    static let shared = PriceHistoryService()

    private typealias Days = [String: [String: Double]]
    private let directory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]

    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Europe/Madrid")
        formatter.dateFormat = "dd-MM-yyyy"
        return formatter
    }()

    /// Precios de los días anteriores a hoy en los que hay dato, en orden cronológico
    func history(stationID: String, municipality: String, fuel: FuelType, days: Int = 30) async throws -> [PricePoint] {
        guard let product = fuel.productID else { return [] }
        let url = directory.appendingPathComponent("historico-\(municipality)-\(product).json")
        var stored = (try? JSONDecoder().decode(Days.self, from: Data(contentsOf: url))) ?? [:]

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = Self.formatter.timeZone
        let today = calendar.startOfDay(for: Date())
        let dates = (1...days).compactMap { calendar.date(byAdding: .day, value: -$0, to: today) }
        let missing = dates.map(Self.formatter.string(from:)).filter { stored[$0] == nil }

        var failure: Error?
        // Pocas peticiones a la vez para no saturar el servicio
        for start in stride(from: 0, to: missing.count, by: 5) {
            try Task.checkCancellation()
            let batch = missing[start..<min(start + 5, missing.count)]
            await withTaskGroup(of: (String, Result<[String: Double], Error>).self) { group in
                for day in batch {
                    group.addTask {
                        do {
                            return (day, .success(try await APIService.shared.fetchHistoricPrices(day: day, municipality: municipality, product: product)))
                        } catch {
                            return (day, .failure(error))
                        }
                    }
                }
                for await (day, result) in group {
                    switch result {
                    case .success(let prices) where !prices.isEmpty: stored[day] = prices
                    case .success: break
                    case .failure(let error): failure = error
                    }
                }
            }
        }

        // Solo se conservan los días que todavía interesan
        let wanted = Set(dates.map(Self.formatter.string(from:)))
        stored = stored.filter { wanted.contains($0.key) }
        try? JSONEncoder().encode(stored).write(to: url, options: .atomic)

        let points = dates.reversed().compactMap { date in
            stored[Self.formatter.string(from: date)]?[stationID].map { PricePoint(date: date, price: $0) }
        }
        if points.isEmpty, let failure { throw failure }
        return points
    }
}
