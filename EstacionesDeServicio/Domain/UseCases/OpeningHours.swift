import Foundation

/// Interpreta el horario publicado por el Ministerio, p. ej. "L-V: 07:00-14:00 y 16:00-20:00; S: 24H".
/// No tiene en cuenta festivos.
enum OpeningHours {
    private static let days = ["L", "M", "X", "J", "V", "S", "D"]

    /// `nil` si no se puede saber con seguridad
    static func isOpen(_ schedule: String, at date: Date, timeZone: TimeZone) -> Bool? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.weekday, .hour, .minute], from: date)
        guard let weekday = parts.weekday, let hour = parts.hour, let minute = parts.minute else { return nil }
        let today = (weekday + 5) % 7          // 0 = lunes
        let yesterday = (today + 6) % 7
        let now = hour * 60 + minute

        var todayListed = false
        var open = false
        let segments = schedule.split(separator: ";")
        for segment in segments {
            guard let colon = segment.firstIndex(of: ":") else { return nil }
            guard let range = dayRange(segment[..<colon].trimmingCharacters(in: .whitespaces)) else { return nil }
            let hours = segment[segment.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            guard let intervals = intervals(hours) else { return nil }

            if range.contains(today) {
                todayListed = true
                // Los tramos que cruzan la medianoche terminan después del minuto 1440
                if intervals.contains(where: { now >= $0.start && now < $0.end }) { open = true }
            }
            if range.contains(yesterday), intervals.contains(where: { now + 1440 < $0.end }) {
                open = true
            }
        }
        if open { return true }
        if todayListed { return false }
        // Un único día suelto ("L: 24H") es ambiguo en los datos de origen
        if segments.count == 1, !schedule.prefix(while: { $0 != ":" }).contains("-") { return nil }
        return segments.isEmpty ? nil : false
    }

    private static func dayRange(_ text: String) -> Set<Int>? {
        let ends = text.split(separator: "-").map(String.init)
        guard let first = ends.first.flatMap({ days.firstIndex(of: $0) }),
              let last = ends.last.flatMap({ days.firstIndex(of: $0) }), ends.count <= 2 else { return nil }
        var result: Set<Int> = [first]
        var day = first
        while day != last {
            day = (day + 1) % 7
            result.insert(day)
        }
        return result
    }

    private static func intervals(_ text: String) -> [(start: Int, end: Int)]? {
        if text == "24H" { return [(0, 1440)] }
        var result: [(Int, Int)] = []
        for piece in text.components(separatedBy: " y ") {
            let ends = piece.split(separator: "-").map { minutes(String($0)) }
            guard ends.count == 2, let start = ends[0], var end = ends[1] else { return nil }
            if end == 23 * 60 + 59 { end = 1440 }
            if end <= start { end += 1440 }
            result.append((start, end))
        }
        return result
    }

    private static func minutes(_ text: String) -> Int? {
        let values = text.trimmingCharacters(in: .whitespaces).split(separator: ":").compactMap { Int($0) }
        guard values.count == 2, (0...24).contains(values[0]), (0..<60).contains(values[1]) else { return nil }
        return values[0] * 60 + values[1]
    }
}

extension Gasolinera {
    func isOpen(at date: Date = Date()) -> Bool? {
        // Canarias tiene una hora menos que la península
        let zone = (longitud ?? 0) < -12 && (latitud ?? 90) < 30 ? "Atlantic/Canary" : "Europe/Madrid"
        return OpeningHours.isOpen(horario, at: date, timeZone: TimeZone(identifier: zone) ?? .current)
    }
}
