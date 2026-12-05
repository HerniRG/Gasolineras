import Foundation

/// Caché local de gasolineras en un único archivo binario.
/// Al ser un actor, la lectura y la escritura ocurren fuera del hilo principal.
actor StationStore {
    static let shared = StationStore()

    struct Snapshot {
        let stations: [Gasolinera]
        let savedAt: Date
    }

    private struct CacheFile: Codable {
        let savedAt: Date
        let stations: [CachedStation]
    }

    private struct CachedStation: Codable {
        let id, rotulo, direccion, localidad, provincia, horario: String
        let g95, g98, goa, gop, glp, gnc, gnl, h2, bioet, biod, ester: Double?
        let lon, lat: Double?
        let g95p, dren, gob, adb: Double?
        let mun, prov: String?

        init(_ s: Gasolinera) {
            id = s.id; rotulo = s.rotulo; direccion = s.direccion
            localidad = s.localidad; provincia = s.provincia; horario = s.horario
            g95 = s.precioGasolina95; g98 = s.precioGasolina98
            goa = s.precioGasoleoA; gop = s.precioGasoleoPremium
            glp = s.precioGLP; gnc = s.precioGNC; gnl = s.precioGNL
            h2 = s.precioHidrogeno; bioet = s.precioBioetanol
            biod = s.precioBiodiesel; ester = s.precioEsterMetilico
            lon = s.longitud; lat = s.latitud
            g95p = s.precioGasolina95Premium; dren = s.precioDieselRenovable
            gob = s.precioGasoleoB; adb = s.precioAdblue
            mun = s.municipioID; prov = s.provinciaID
        }

        var station: Gasolinera {
            Gasolinera(
                id: id, rotulo: rotulo, direccion: direccion, localidad: localidad,
                provincia: provincia, horario: horario,
                precioGasolina95: g95, precioGasolina98: g98,
                precioGasoleoA: goa, precioGasoleoPremium: gop,
                precioGLP: glp, precioGNC: gnc, precioGNL: gnl,
                precioHidrogeno: h2, precioBioetanol: bioet,
                precioBiodiesel: biod, precioEsterMetilico: ester,
                longitud: lon, latitud: lat,
                precioGasolina95Premium: g95p, precioDieselRenovable: dren,
                precioGasoleoB: gob, precioAdblue: adb,
                municipioID: mun, provinciaID: prov
            )
        }
    }

    private let fileURL: URL

    init(directory: URL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]) {
        fileURL = directory.appendingPathComponent("gasolineras-v2.plist")
    }

    func load() -> Snapshot? {
        guard let data = try? Data(contentsOf: fileURL),
              let file = try? PropertyListDecoder().decode(CacheFile.self, from: data),
              !file.stations.isEmpty else { return nil }
        return Snapshot(stations: file.stations.map(\.station), savedAt: file.savedAt)
    }

    func save(_ stations: [Gasolinera], at date: Date = Date()) throws {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let data = try encoder.encode(CacheFile(savedAt: date, stations: stations.map(CachedStation.init)))
        try data.write(to: fileURL, options: .atomic)
    }
}
