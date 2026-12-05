import Foundation

enum Format {
    private static let locale = Locale(identifier: "es_ES")

    static func price(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(3)).locale(locale)) + " €"
    }

    static func euros(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(2)).locale(locale)) + " €"
    }

    static func distance(_ meters: Double) -> String {
        if meters < 1000 { return "\(Int(meters.rounded())) m" }
        return (meters / 1000).formatted(.number.precision(.fractionLength(1)).locale(locale)) + " km"
    }

    static func difference(_ value: Double) -> String {
        if abs(value) < 0.0005 { return "En la media" }
        let amount = abs(value).formatted(.number.precision(.fractionLength(3)).locale(locale))
        return value < 0 ? "\(amount) €/L bajo la media" : "\(amount) €/L sobre la media"
    }
}
