import Foundation

/// Cadena a la que pertenece una gasolinera, para aplicar descuentos y filtrar
struct StationNetwork: Identifiable, Hashable, Sendable {
    let id: String
    let name: String

    /// Marcas que comparten tarjeta y descuentos
    private static let families = ["campsa": "repsol", "petronor": "repsol", "cepsa": "moeve"]

    private static let names = [
        "repsol": "Repsol", "moeve": "Moeve", "galp": "Galp", "ballenoil": "Ballenoil", "plenergy": "Plenergy",
        "shell": "Shell", "petroprix": "Petroprix", "carrefour": "Carrefour", "bp": "BP", "avia": "Avia", "q8": "Q8",
        "alcampo": "Alcampo", "eroski": "Eroski", "bonarea": "bonÀrea", "tamoil": "Tamoil", "esclatoil": "Esclatoil",
        "disa": "Disa", "eni": "Eni"
    ]

    /// Aclara qué entra cuando la cadena agrupa varios rótulos
    var members: String? {
        switch id {
        case "repsol": return "Incluye Repsol, Campsa y Petronor"
        case "moeve": return "Incluye Moeve y Cepsa"
        default: return nil
        }
    }

    var brand: Brand? { Brand.from(rotulo: name) }

    /// Las marcas conocidas se agrupan; el resto, por rótulo idéntico
    static func of(rotulo: String) -> StationNetwork {
        if let brand = Brand.from(rotulo: rotulo) {
            let id = families[brand.id] ?? brand.id
            return StationNetwork(id: id, name: names[id] ?? Format.placeName(rotulo))
        }
        let key = rotulo.folding(options: .diacriticInsensitive, locale: nil).uppercased()
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
        // Como se ve en la lista: muchos son siglas, como "GM OIL"
        return StationNetwork(id: "r:" + key, name: key)
    }
}

struct Discount: Codable, Identifiable, Equatable, Sendable {
    enum Scope: String, Codable, Sendable { case station, network }
    enum Kind: String, Codable, Sendable { case percent, cents }

    var scope: Scope
    /// Identificador de la gasolinera o de la cadena
    var target: String
    var name: String
    /// Dirección, cuando es de una sola gasolinera
    var detail: String?
    var kind: Kind
    /// Porcentaje, o céntimos por litro
    var value: Double
    var isActive = true
    /// Número de la tarjeta de fidelización
    var card: String?

    var id: String { "\(scope.rawValue):\(target)" }

    var label: String {
        let number = value.formatted(.number.precision(.fractionLength(0...2)))
        return kind == .percent ? "\(number) %" : "\(number) cts/l"
    }

    func applied(to price: Double) -> Double {
        let result = kind == .percent ? price * (1 - value / 100) : price - value / 100
        // Los surtidores trabajan con milésimas
        return max(0, (result * 1000).rounded() / 1000)
    }
}

/// Descuentos guardados en el grupo compartido, para que también los usen los widgets y Siri.
/// Se consulta desde varios hilos.
final class DiscountBook: @unchecked Sendable {
    static let shared = DiscountBook(defaults: UserDefaults(suiteName: WidgetSnapshot.appGroup) ?? .standard)
    private static let key = "discounts"

    private let defaults: UserDefaults
    private let lock = NSLock()
    private var byID: [String: Discount] = [:]
    /// Calcular la cadena de un rótulo es caro para hacerlo en cada precio
    private var networkByRotulo: [String: String] = [:]

    init(defaults: UserDefaults) {
        self.defaults = defaults
        reload()
    }

    /// Vuelve a leer lo guardado, por si lo cambió otro proceso
    func reload() {
        let saved = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([Discount].self, from: $0) } ?? []
        lock.lock(); defer { lock.unlock() }
        byID = Dictionary(saved.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
    }

    var all: [Discount] {
        lock.lock(); defer { lock.unlock() }
        return byID.values.sorted { $0.name != $1.name ? $0.name < $1.name : $0.id < $1.id }
    }

    func save(_ discount: Discount) { change { $0[discount.id] = discount } }
    func remove(_ id: String) { change { $0[id] = nil } }

    private func change(_ edit: (inout [String: Discount]) -> Void) {
        lock.lock()
        edit(&byID)
        let data = try? JSONEncoder().encode(Array(byID.values))
        lock.unlock()
        defaults.set(data, forKey: Self.key)
    }

    /// El que se aplica a una gasolinera. No se suman: el suyo propio manda sobre el de la cadena.
    func discount(stationID: String, rotulo: String) -> Discount? {
        lock.lock(); defer { lock.unlock() }
        guard !byID.isEmpty else { return nil }
        if let own = byID["station:\(stationID)"], own.isActive { return own }
        let network: String
        if let cached = networkByRotulo[rotulo] {
            network = cached
        } else {
            network = StationNetwork.of(rotulo: rotulo).id
            networkByRotulo[rotulo] = network
        }
        guard let shared = byID["network:\(network)"], shared.isActive else { return nil }
        return shared
    }
}
