import SwiftUI

/// How a line looks and moves, read from the song itself.
struct LyricMood: Equatable, Sendable {
    /// Short lines are said louder.
    var size: CGFloat = 1
    /// Seconds a line takes to arrive. Fast parts snap, slow ones float.
    var pace: Double = 0.75
    /// Light behind the words, from 0 to 1. Grows each time a line returns.
    var light: Double = 0
    /// Nobody sings for a while.
    var isResting = false
    /// The first words after a rest.
    var isArrival = false

    /// Before the first line.
    static let opening = LyricMood(pace: 1, isResting: true)
}

extension Lyrics {
    /// One for each line.
    var moods: [LyricMood] {
        func key(_ text: String) -> String { text.lowercased().filter { $0.isLetter || $0.isNumber } }
        let totals = Dictionary(lines.map { (key($0.text), 1) }, uniquingKeysWith: +)
        var seen: [String: Int] = [:]
        var lastSung: TimeInterval?
        return lines.indices.map { index in
            let line = lines[index], id = key(line.text)
            // The last line has no next one to tell how long it is.
            let length = lines.indices.contains(index + 1) ? lines[index + 1].time - line.time : 4
            var mood = LyricMood()
            mood.pace = min(max(length * 0.15, 0.45), 0.6)
            guard !id.isEmpty else {
                mood.isResting = length >= 3
                return mood
            }
            mood.size = switch line.text.count {
            case ...10: 1.6
            case ...18: 1.3
            case ...44: 1
            default: 0.86
            }
            seen[id, default: 0] += 1
            if totals[id, default: 1] > 1 { mood.light = min(0.3 + Double(seen[id] ?? 1) * 0.15, 0.9) }
            // Marked as an empty line, or only by the time that passes.
            let before = index > 0 ? lines[index - 1] : nil
            let rest = line.time - (before.map { $0.text.isEmpty ? $0.time : $0.time + 6 } ?? 0)
            mood.isArrival = rest >= 4 && lastSung != line.time
            lastSung = line.time
            return mood
        }
    }
}

extension Lyrics {
    /// The words of a line, with their own time if it is known. Otherwise
    /// they share the time of the line by their length, which is close, as
    /// longer words take longer to sing.
    func words(of index: Int) -> [Word] {
        let line = lines[index]
        guard line.words.isEmpty else { return line.words }
        let parts = line.text.split(separator: " ").map(String.init)
        guard !parts.isEmpty else { return [] }
        let shares = parts.map { Double(min($0.filter(\.isLetter).count, 9)) + 2 }, total = shares.reduce(0, +)
        let gap = lines.indices.contains(index + 1) ? lines[index + 1].time - line.time : 5
        // A long gap is a rest after the line, not a slow line.
        let length = min(gap * 0.8, total * 0.066)
        var time = line.time
        return zip(parts, shares).enumerated().map { place, part in
            defer { time += length * part.1 / total }
            return Word(time: time, end: time + length * part.1 / total, text: part.0, isLast: place == parts.count - 1)
        }
    }
}

extension Lyrics {
    /// With a line of its own for every time nobody sings for a while, also
    /// where the lyrics do not mark it, and none for shorter ones.
    var withRests: Lyrics {
        var result: [Line] = []
        if let first = lines.first, !first.text.isEmpty, first.time >= 4 { result.append(Line(time: 0, text: "")) }
        for (index, line) in lines.enumerated() {
            guard lines.indices.contains(index + 1) else {
                if !line.text.isEmpty { result.append(line) }
                break
            }
            let next = lines[index + 1]
            if line.text.isEmpty {
                if next.time - line.time >= 3, result.last?.text.isEmpty != true { result.append(line) }
                continue
            }
            result.append(line)
            let end = (words(of: index).last?.end ?? line.time) + 0.6
            if !next.text.isEmpty, next.time - end >= 4 { result.append(Line(time: end, text: "")) }
        }
        return Lyrics(lines: result)
    }
}
