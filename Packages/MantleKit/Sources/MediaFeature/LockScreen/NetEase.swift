import Foundation

/// The part of NetEase Cloud Music that has lyrics. It is not an official
/// interface, so anything unexpected counts as nothing found.
enum NetEase {
    struct Search: Decodable {
        struct Result: Decodable { var songs: [Song]? }
        struct Artist: Decodable { var name: String }
        struct Song: Decodable {
            var id: Int
            var name: String
            var artists: [Artist]
            var duration: Double

            var record: LyricsFinder.Record {
                .init(trackName: name, artistName: artists.map(\.name).joined(separator: ", "), duration: duration / 1000)
            }
        }
        var result: Result?
    }

    struct Answer: Decodable {
        struct Text: Decodable { var lyric: String? }
        var lrc: Text?
        /// With the time of every word.
        var yrc: Text?
    }

    static func searchURL(title: String, artist: String) -> URL? {
        LyricsFinder.url("https://music.163.com/api/search/get", [("s", "\(title) \(artist)"), ("type", "1"), ("limit", "10")])
    }

    static func lyricsURL(of id: Int) -> URL? {
        LyricsFinder.url("https://music.163.com/api/song/lyric", [("id", String(id)), ("lv", "1"), ("yv", "1")])
    }

    static func lyrics(in answer: Answer) -> Lyrics? {
        let timed = answer.yrc?.lyric.flatMap(words) ?? answer.lrc?.lyric.flatMap { Lyrics(lrc: $0) }
        guard let lines = timed?.lines else { return nil }
        // Credits come first, with any role in Chinese, and sometimes under the title.
        let start = lines.indices.first {
            let text = lines[$0].text
            return !(text.isEmpty || isCredit(text) || text.contains(/^[\p{Han}\/ ]{2,10}\s*[:：]/) || $0 < 4 && text.contains(" - "))
        } ?? lines.endIndex
        let sung = lines[start...].filter { !isCredit($0.text) }
        guard sung.count(where: { !$0.text.isEmpty }) > 1 else { return nil }
        return Lyrics(lines: sung).withRests
    }

    private static func isCredit(_ text: String) -> Bool {
        text.contains(/^\s*(?:(?:作词|作詞|作曲|词|詞|曲|编曲|編曲|制作人|製作人|制作|监制|混音|母带|录音|出品|发行|OP|SP)\s*[:：]|(?i:(?:written|composed|produced|arranged|mixed|mastered|lyrics|music) by\s*[:：]?))/)
    }

    /// Rows such as `[8970,2040](8970,240,0)You (9210,240,0)know`, in milliseconds.
    private static func words(_ text: String) -> Lyrics? {
        var lines: [Lyrics.Line] = []
        for row in text.split(whereSeparator: \.isNewline) {
            guard let head = row.prefixMatch(of: /\[(\d+),\d+\]/), let start = Double(head.1) else { continue }
            let marks = Array(row[head.range.upperBound...].matches(of: /\((\d+),(\d+),\d+\)/))
            var words: [Lyrics.Word] = [], whole = ""
            for (index, mark) in marks.enumerated() {
                let end = marks.indices.contains(index + 1) ? marks[index + 1].range.lowerBound : row.endIndex
                let piece = String(row[mark.range.upperBound..<end]), text = piece.trimmingCharacters(in: .whitespaces)
                whole += piece
                guard !text.isEmpty, let time = Double(mark.1), let length = Double(mark.2) else { continue }
                words.append(.init(time: time / 1000, end: (time + max(length, 50)) / 1000, text: text, isLast: piece.last?.isWhitespace != true))
            }
            lines.append(.init(time: start / 1000, text: whole.trimmingCharacters(in: .whitespaces), words: words))
        }
        return lines.contains { !$0.words.isEmpty } ? Lyrics(lines: lines.sorted { $0.time < $1.time }) : nil
    }
}
