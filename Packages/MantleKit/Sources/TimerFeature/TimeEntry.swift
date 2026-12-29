import Foundation

/// Reads a time the way people type it, such as "25", "1h30" or "1:30".
enum TimeEntry {
    static let longest: TimeInterval = 24 * 3600
    private static let accepted = Set("0123456789hms:., ")

    /// The text after typing more of it. Anything that is no time is left out.
    static func adding(_ typed: String, to text: String) -> String {
        String((text + typed.lowercased().filter(accepted.contains)).prefix(9))
    }

    static func duration(from text: String) -> TimeInterval? {
        let text = text.lowercased().filter { !$0.isWhitespace }.replacing(",", with: ".")
        let seconds = text.contains(":") ? clock(text) : units(text)
        return seconds.flatMap { $0 >= 1 && $0 <= longest ? $0 : nil }
    }

    /// Minutes and seconds, or hours, minutes and seconds.
    private static func clock(_ text: String) -> TimeInterval? {
        let parts = text.split(separator: ":", omittingEmptySubsequences: false).map { Int($0) }
        guard (2...3).contains(parts.count) else { return nil }
        return parts.reduce(0) { total, part in
            guard let total, let part, part >= 0 else { return nil }
            return total * 60 + TimeInterval(part)
        }
    }

    private static func units(_ text: String) -> TimeInterval? {
        var total: TimeInterval = 0, number = ""
        // A number on its own is in minutes, and after a unit in the next smaller one.
        var size: TimeInterval = 60, limit = TimeInterval.infinity
        for character in text {
            guard let unit: TimeInterval = ["h": 3600, "m": 60, "s": 1][character] else {
                number.append(character)
                continue
            }
            guard unit < limit, let value = Double(number) else { return nil }
            total += value * unit
            number = ""
            limit = unit
            size = max(unit / 60, 1)
        }
        guard !number.isEmpty else { return total }
        guard size < limit, let value = Double(number) else { return nil }
        return total + value * size
    }
}
