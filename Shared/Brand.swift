import Foundation
import SwiftUI

/// Marca de una gasolinera, deducida del rótulo que da el Ministerio
struct Brand: Equatable {
    let id: String
    let short: String
    let color: Color
    var darkText = false

    /// Rótulo → marca. Las marcas de ≥5 letras se buscan dentro del texto; las cortas, como palabra suelta.
    private static let all: [(keys: [String], brand: Brand)] = [
        (["REPSOL"], Brand(id: "repsol", short: "R", color: Color(red: 0.96, green: 0.45, blue: 0.10))),
        (["CEPSA"], Brand(id: "cepsa", short: "C", color: Color(red: 0.78, green: 0.16, blue: 0.12))),
        (["MOEVE"], Brand(id: "moeve", short: "M", color: Color(red: 0.0, green: 0.62, blue: 0.42))),
        (["GALP"], Brand(id: "galp", short: "G", color: Color(red: 0.95, green: 0.42, blue: 0.13))),
        (["BALLENOIL"], Brand(id: "ballenoil", short: "B", color: Color(red: 0.0, green: 0.40, blue: 0.70))),
        (["PLENERGY"], Brand(id: "plenergy", short: "P", color: Color(red: 0.0, green: 0.60, blue: 0.60))),
        (["SHELL"], Brand(id: "shell", short: "S", color: Color(red: 1.0, green: 0.84, blue: 0.0), darkText: true)),
        (["PETROPRIX"], Brand(id: "petroprix", short: "P", color: Color(red: 0.89, green: 0.02, blue: 0.07))),
        (["PETRONOR"], Brand(id: "petronor", short: "PN", color: Color(red: 0.0, green: 0.33, blue: 0.65))),
        (["CARREFOUR"], Brand(id: "carrefour", short: "C", color: Color(red: 0.0, green: 0.31, blue: 0.62))),
        (["BP"], Brand(id: "bp", short: "bp", color: Color(red: 0.0, green: 0.60, blue: 0.23))),
        (["AVIA"], Brand(id: "avia", short: "A", color: Color(red: 0.89, green: 0.0, blue: 0.10))),
        (["Q8"], Brand(id: "q8", short: "Q8", color: Color(red: 0.04, green: 0.24, blue: 0.56))),
        (["ALCAMPO"], Brand(id: "alcampo", short: "A", color: Color(red: 0.85, green: 0.10, blue: 0.15))),
        (["EROSKI"], Brand(id: "eroski", short: "E", color: Color(red: 0.88, green: 0.10, blue: 0.20))),
        (["BONAREA"], Brand(id: "bonarea", short: "B", color: Color(red: 0.0, green: 0.55, blue: 0.25))),
        (["CAMPSA"], Brand(id: "campsa", short: "C", color: Color(red: 0.85, green: 0.15, blue: 0.15))),
        (["TAMOIL"], Brand(id: "tamoil", short: "T", color: Color(red: 0.0, green: 0.45, blue: 0.75))),
        (["ESCLATOIL"], Brand(id: "esclatoil", short: "E", color: Color(red: 0.95, green: 0.55, blue: 0.0))),
        (["DISA"], Brand(id: "disa", short: "D", color: Color(red: 0.0, green: 0.35, blue: 0.65))),
        (["ENI"], Brand(id: "eni", short: "E", color: Color(red: 1.0, green: 0.80, blue: 0.0), darkText: true)),
    ]

    static func from(rotulo: String) -> Brand? {
        let text = rotulo.folding(options: .diacriticInsensitive, locale: nil).uppercased()
        // Repsol Butano vende bombonas, no combustible de estación
        guard !text.contains("BUTANO") else { return nil }
        let words = Set(text.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init))
        return all.first { entry in
            entry.keys.contains { $0.count >= 5 ? text.contains($0) : words.contains($0) }
        }?.brand
    }
}

extension Gasolinera {
    var brand: Brand? { Brand.from(rotulo: rotulo) }
}
