import Foundation

enum Format {
    private static let locale = Locale(identifier: "es_ES")

    static func price(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(3)).locale(locale)) + " €"
    }

    static func unitPrice(_ value: Double, fuel: FuelType) -> String {
        switch fuel {
        case .gnc, .gnl, .hidrogeno: return price(value) + "/kg"
        default: return price(value) + "/L"
        }
    }

    static func euros(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(2)).locale(locale)) + " €"
    }

    static func distance(_ meters: Double) -> String {
        if meters < 1000 { return "\(Int(meters.rounded())) m" }
        return (meters / 1000).formatted(.number.precision(.fractionLength(1)).locale(locale)) + " km"
    }

    /// Para "Precios …": "de hace 5 minutos" si son de hoy, "del 20 dic" si son de otro día
    static func priceAge(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) {
            return "de " + date.formatted(.relative(presentation: .named).locale(locale))
        }
        return "del " + date.formatted(.dateTime.day().month(.abbreviated).locale(locale))
    }

    /// "8 min" o "1 h 05 min"
    static func duration(_ seconds: TimeInterval) -> String {
        let minutes = max(1, Int((seconds / 60).rounded()))
        guard minutes >= 60 else { return "\(minutes) min" }
        return "\(minutes / 60) h \(String(format: "%02d", minutes % 60)) min"
    }

    static func difference(_ value: Double, fuel: FuelType) -> String {
        if abs(value) < 0.0005 { return "En la media" }
        let amount = unitPrice(abs(value), fuel: fuel)
        return value < 0 ? "\(amount) bajo la media" : "\(amount) sobre la media"
    }

    private static let particles: Set<String> = ["de", "del", "la", "las", "los", "el", "y", "e", "a", "al", "en", "con"]
    private static let romans: Set<String> = ["II", "III", "IV", "VI", "VII", "VIII", "IX", "XI", "XII", "XIII", "XXIII"]

    /// El Ministerio publica muchos nombres en mayúsculas; los textos que ya mezclan se respetan
    static func placeName(_ text: String) -> String {
        // Basta con que casi todo vaya en mayúsculas: a veces se cuela un "km"
        let letters = text.filter(\.isLetter)
        guard letters.filter(\.isLowercase).count * 5 < letters.count else { return text }
        // "CTRA.M-403" son dos palabras
        let spaced = text.replacingOccurrences(of: "(\\p{L}{2,}\\.)(?=\\p{L})", with: "$1 ", options: .regularExpression)
        return spaced.split(separator: " ").enumerated().map { index, part in
            let word = String(part)
            let bare = word.trimmingCharacters(in: .punctuationCharacters)
            let lower = word.lowercased(with: locale)
            if lower.hasPrefix("s/n") || bare.lowercased() == "km" { return lower }
            // Carreteras, portales y números romanos
            if word.contains(where: \.isNumber) || romans.contains(bare) { return word }
            if index > 0 && particles.contains(lower) { return lower }
            var startsWord = true
            return String(lower.map { character -> String in
                defer { startsWord = "-/(.".contains(character) }
                return startsWord ? String(character).uppercased(with: locale) : String(character)
            }.joined())
        }.joined(separator: " ")
    }
}
