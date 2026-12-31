import Foundation
import MapKit

struct Gasolinera: Identifiable, Codable {
    let id: String
    let rotulo: String
    let direccion: String
    let localidad: String
    let provincia: String
    let horario: String
    let precioGasolina95: Double?
    let precioGasolina98: Double?
    let precioGasoleoA: Double?
    let precioGasoleoPremium: Double?
    let precioGLP: Double?
    let precioGNC: Double?
    let precioGNL: Double? // Nuevo combustible
    let precioHidrogeno: Double? // Nuevo combustible
    let precioBioetanol: Double? // Nuevo combustible
    let precioBiodiesel: Double? // Nuevo combustible
    let precioEsterMetilico: Double? // Nuevo combustible
    let longitud: Double?
    let latitud: Double?
    var distancia: Double?
    var precioGasolina95Premium: Double?
    var precioDieselRenovable: Double?
    var precioGasoleoB: Double?
    var precioAdblue: Double?
    var municipioID: String?
    var provinciaID: String?
    
    enum CodingKeys: String, CodingKey {
        case id = "IDEESS"
        case rotulo = "Rótulo"
        case direccion = "Dirección"
        case localidad = "Localidad"
        case provincia = "Provincia"
        case horario = "Horario"
        case precioGasolina95 = "Precio Gasolina 95 E5"
        case precioGasolina98 = "Precio Gasolina 98 E5"
        case precioGasoleoA = "Precio Gasoleo A"
        case precioGasoleoPremium = "Precio Gasoleo Premium"
        case precioGLP = "Precio Gases licuados del petróleo"
        case precioGNC = "Precio Gas Natural Comprimido"
        case precioGNL = "Precio Gas Natural Licuado" // Mapeo para GNL
        case precioHidrogeno = "Precio Hidrogeno" // Mapeo para Hidrógeno
        case precioBioetanol = "Precio Bioetanol" // Mapeo para Bioetanol
        case precioBiodiesel = "Precio Biodiesel" // Mapeo para Biodiesel
        case precioEsterMetilico = "Precio Éster metílico" // Mapeo para Éster Metílico
        case longitud = "Longitud (WGS84)"
        case latitud = "Latitud"
        case precioGasolina95Premium = "Precio Gasolina 95 E5 Premium"
        case precioDieselRenovable = "Precio Diésel Renovable"
        case precioGasoleoB = "Precio Gasoleo B"
        case precioAdblue = "Precio Adblue"
        case municipioID = "IDMunicipio"
        case provinciaID = "IDProvincia"
    }
    
    /// Claves antiguas que se siguen aceptando como alternativa
    private enum LegacyCodingKeys: String, CodingKey {
        case precioGLP = "Precio GLP"
    }
    
    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitud ?? 0.0, longitude: longitud ?? 0.0)
    }
    
    // Inicializador manual actualizado
    init(
        id: String = UUID().uuidString,
        rotulo: String,
        direccion: String,
        localidad: String,
        provincia: String,
        horario: String,
        precioGasolina95: Double?,
        precioGasolina98: Double?,
        precioGasoleoA: Double?,
        precioGasoleoPremium: Double?,
        precioGLP: Double?,
        precioGNC: Double?,
        precioGNL: Double?, // Nuevo parámetro
        precioHidrogeno: Double?, // Nuevo parámetro
        precioBioetanol: Double?, // Nuevo parámetro
        precioBiodiesel: Double?, // Nuevo parámetro
        precioEsterMetilico: Double?, // Nuevo parámetro
        longitud: Double?,
        latitud: Double?,
        distancia: Double? = nil,
        precioGasolina95Premium: Double? = nil,
        precioDieselRenovable: Double? = nil,
        precioGasoleoB: Double? = nil,
        precioAdblue: Double? = nil,
        municipioID: String? = nil,
        provinciaID: String? = nil
    ) {
        self.id = id
        self.rotulo = rotulo
        self.direccion = direccion
        self.localidad = localidad
        self.provincia = provincia
        self.horario = horario
        self.precioGasolina95 = precioGasolina95
        self.precioGasolina98 = precioGasolina98
        self.precioGasoleoA = precioGasoleoA
        self.precioGasoleoPremium = precioGasoleoPremium
        self.precioGLP = precioGLP
        self.precioGNC = precioGNC
        self.precioGNL = precioGNL
        self.precioHidrogeno = precioHidrogeno
        self.precioBioetanol = precioBioetanol
        self.precioBiodiesel = precioBiodiesel
        self.precioEsterMetilico = precioEsterMetilico
        self.longitud = longitud
        self.latitud = latitud
        self.distancia = distancia
        self.precioGasolina95Premium = precioGasolina95Premium
        self.precioDieselRenovable = precioDieselRenovable
        self.precioGasoleoB = precioGasoleoB
        self.precioAdblue = precioAdblue
        self.municipioID = municipioID
        self.provinciaID = provinciaID
    }
    
    // Sobrescribe el inicializador de Codable
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        rotulo = try container.decode(String.self, forKey: .rotulo)
        // La fuente deja a veces comas sueltas al final
        direccion = try container.decode(String.self, forKey: .direccion)
            .trimmingCharacters(in: CharacterSet(charactersIn: " ,"))
        localidad = try container.decode(String.self, forKey: .localidad)
        provincia = try container.decode(String.self, forKey: .provincia)
        horario = try container.decode(String.self, forKey: .horario)
        
        // Parse prices
        precioGasolina95 = Gasolinera.decodePrice(for: .precioGasolina95, from: container)
        precioGasolina98 = Gasolinera.decodePrice(for: .precioGasolina98, from: container)
        precioGasoleoA = Gasolinera.decodePrice(for: .precioGasoleoA, from: container)
        precioGasoleoPremium = Gasolinera.decodePrice(for: .precioGasoleoPremium, from: container)
        let legacyContainer = try decoder.container(keyedBy: LegacyCodingKeys.self)
        precioGLP = Gasolinera.decodePrice(for: .precioGLP, from: container)
            ?? Gasolinera.decodePrice(for: .precioGLP, from: legacyContainer)
        precioGNC = Gasolinera.decodePrice(for: .precioGNC, from: container)
        precioGNL = Gasolinera.decodePrice(for: .precioGNL, from: container) // Decodificación de GNL
        precioHidrogeno = Gasolinera.decodePrice(for: .precioHidrogeno, from: container) // Decodificación de Hidrógeno
        precioBioetanol = Gasolinera.decodePrice(for: .precioBioetanol, from: container) // Decodificación de Bioetanol
        precioBiodiesel = Gasolinera.decodePrice(for: .precioBiodiesel, from: container) // Decodificación de Biodiesel
        precioEsterMetilico = Gasolinera.decodePrice(for: .precioEsterMetilico, from: container) // Decodificación de Éster Metílico
        
        precioGasolina95Premium = Gasolinera.decodePrice(for: .precioGasolina95Premium, from: container)
        precioDieselRenovable = Gasolinera.decodePrice(for: .precioDieselRenovable, from: container)
        precioGasoleoB = Gasolinera.decodePrice(for: .precioGasoleoB, from: container)
        precioAdblue = Gasolinera.decodePrice(for: .precioAdblue, from: container)
        municipioID = try container.decodeIfPresent(String.self, forKey: .municipioID)
        provinciaID = try container.decodeIfPresent(String.self, forKey: .provinciaID)
        
        // Parse coordinates
        longitud = Gasolinera.decodeCoordinate(for: .longitud, from: container)
        latitud = Gasolinera.decodeCoordinate(for: .latitud, from: container)
    }
    
    /// Método auxiliar para decodificar precios
    private static func decodePrice<Key: CodingKey>(for key: Key, from container: KeyedDecodingContainer<Key>) -> Double? {
        guard let stringValue = try? container.decodeIfPresent(String.self, forKey: key), !stringValue.isEmpty else {
            return nil
        }
        let normalizedValue = stringValue.replacingOccurrences(of: ",", with: ".")
        return Double(normalizedValue)
    }
    
    /// Método auxiliar para decodificar coordenadas
    private static func decodeCoordinate(for key: CodingKeys, from container: KeyedDecodingContainer<CodingKeys>) -> Double? {
        guard let stringValue = try? container.decodeIfPresent(String.self, forKey: key), !stringValue.isEmpty else {
            return nil
        }
        let normalizedValue = stringValue.replacingOccurrences(of: ",", with: ".")
        return Double(normalizedValue)
    }
}

extension Gasolinera {
    /// Lo que paga el usuario: el precio oficial con su descuento, si tiene
    func price(for fuelType: FuelType) -> Double? {
        guard let price = listPrice(for: fuelType) else { return nil }
        return discount?.applied(to: price) ?? price
    }

    var discount: Discount? { DiscountBook.shared.discount(stationID: id, rotulo: rotulo) }

    var network: StationNetwork { StationNetwork.of(rotulo: rotulo) }

    /// El precio publicado por el Ministerio
    func listPrice(for fuelType: FuelType) -> Double? {
        switch fuelType {
        case .gasolina95:
            return precioGasolina95
        case .gasolina95Premium:
            return precioGasolina95Premium
        case .dieselRenovable:
            return precioDieselRenovable
        case .gasoleoB:
            return precioGasoleoB
        case .adblue:
            return precioAdblue
        case .gasolina98:
            return precioGasolina98
        case .gasoleoA:
            return precioGasoleoA
        case .gasoleoPremium:
            return precioGasoleoPremium
        case .glp:
            return precioGLP
        case .gnc:
            return precioGNC
        case .gnl:
            return precioGNL
        case .hidrogeno:
            return precioHidrogeno
        case .bioetanol:
            return precioBioetanol
        case .biodiesel:
            return precioBiodiesel
        case .esterMetilico:
            return precioEsterMetilico
        }
    }
}

extension Gasolinera {
    var localidadLegible: String { Format.placeName(localidad) }

    /// Dirección y localidad, para mostrar
    var ubicacion: String { "\(Format.placeName(direccion)), \(localidadLegible)" }

    /// Añade la provincia solo cuando aporta algo
    var ubicacionCompleta: String {
        localidad.compare(provincia, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
            ? ubicacion : "\(ubicacion) (\(Format.placeName(provincia)))"
    }
}
