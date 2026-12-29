import Foundation

extension Lyrics {
    /// Reads the part of a Lyricsfile that has the time of every word. Not a
    /// full YAML reader: anything it does not expect makes it give up, and the
    /// lines are used without words.
    init?(lyricsfile: String) {
        struct Item { var text = "", start: Double?, end: Double? }
        var items: [(line: Item, words: [Item])] = []
        var isInside = false
        for row in lyricsfile.split(whereSeparator: \.isNewline) {
            if row.first != " ", row.first != "-" {
                isInside = row.hasPrefix("lines:")
                continue
            }
            guard isInside else { continue }
            var rest = row[...], column = 0
            while rest.first == " " { rest.removeFirst(); column += 1 }
            if rest.hasPrefix("- ") {
                if column == 0 { items.append((Item(), [])) } else if !items.isEmpty { items[items.count - 1].words.append(Item()) }
                rest = rest.dropFirst(2)
                column += 2
            }
            guard !items.isEmpty, let colon = rest.firstIndex(of: ":") else { return nil }
            let key = rest[..<colon], value = rest[rest.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            let last = items.count - 1, isWord = column > 2
            if isWord, items[last].words.isEmpty { return nil }
            func set(_ change: (inout Item) -> Void) {
                if isWord { change(&items[last].words[items[last].words.count - 1]) } else { change(&items[last].line) }
            }
            switch key {
            case "text":
                guard let text = Self.scalar(value) else { return nil }
                set { $0.text = text }
            case "start_ms": set { $0.start = Double(value).map { $0 / 1000 } }
            case "end_ms": set { $0.end = Double(value).map { $0 / 1000 } }
            default: break
            }
        }
        var lines: [Line] = []
        for (index, item) in items.enumerated() {
            guard let start = item.line.start else { return nil }
            let next = items.indices.contains(index + 1) ? items[index + 1].line.start : nil
            let end = item.line.end ?? next ?? start + 4
            var words: [Word] = []
            for (place, word) in item.words.enumerated() {
                guard let time = word.start else { return nil }
                let following = item.words.indices.contains(place + 1) ? item.words[place + 1].start : nil
                let text = word.text.trimmingCharacters(in: .whitespaces)
                guard !text.isEmpty else { continue }
                words.append(Word(time: time, end: max(word.end ?? following ?? end, time + 0.05), text: text, isLast: word.text.last?.isWhitespace != true))
            }
            // Pauses are only gaps here, so they get a line of their own.
            if let previous = items.indices.contains(index - 1) ? items[index - 1].line.end : nil, start - previous >= 4 {
                lines.append(Line(time: previous + 0.4, text: ""))
            }
            lines.append(Line(time: start, text: item.line.text, words: words))
        }
        guard lines.contains(where: { !$0.words.isEmpty }) else { return nil }
        self.lines = lines.sorted { $0.time < $1.time }
    }

    private static func scalar(_ value: String) -> String? {
        guard let quote = value.first, quote == "'" || quote == "\"" else { return value }
        // Text that goes on in the next row.
        guard value.count >= 2, value.last == quote else { return nil }
        let inner = String(value.dropFirst().dropLast())
        if quote == "'" { return inner.replacingOccurrences(of: "''", with: "'") }
        return try? JSONDecoder().decode(String.self, from: Data("\"\(inner)\"".utf8))
    }
}
