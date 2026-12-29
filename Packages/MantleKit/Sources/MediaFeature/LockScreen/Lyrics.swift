import Foundation

/// The lines of a song with the time each one starts.
struct Lyrics: Equatable, Sendable {
    struct Word: Equatable, Sendable {
        let time: TimeInterval
        let end: TimeInterval
        let text: String
        /// Whether a space follows.
        let isLast: Bool
    }

    struct Line: Equatable, Sendable {
        let time: TimeInterval
        let text: String
        /// Empty if only the line is timed.
        var words: [Word] = []
    }

    let lines: [Line]

    init(lines: [Line]) { self.lines = lines }

    /// - Parameter lrc: Lines such as `[01:23.45] text`, some with more than one time.
    init?(lrc: String) {
        var lines: [Line] = []
        for row in lrc.split(whereSeparator: \.isNewline) {
            var rest = row.trimmingPrefix { $0.isWhitespace }
            var times: [TimeInterval] = []
            while let match = rest.prefixMatch(of: /\[(\d{1,3}):(\d{1,2}(?:\.\d{1,3})?)\]\s*/) {
                if let minutes = Double(match.1), let seconds = Double(match.2) { times.append(minutes * 60 + seconds) }
                rest = rest[match.range.upperBound...]
            }
            let text = String(rest).trimmingCharacters(in: .whitespaces)
            lines += times.map { Line(time: $0, text: text) }
        }
        guard lines.contains(where: { !$0.text.isEmpty }) else { return nil }
        self.lines = lines.sorted { $0.time < $1.time }
    }

    /// The line being sung, or nil before the first.
    func index(at position: TimeInterval) -> Int? { lines.lastIndex { $0.time <= position } }
}

/// Finds lyrics on LRCLIB, a free database. Sends only the song, artist,
/// album and length, and remembers the answer while Mantle runs.
///
/// Lyrics that are out of time are worse than none, so it takes only those
/// written for this very recording.
actor LyricsFinder {
    struct Record: Decodable {
        var trackName: String?
        var artistName: String?
        var duration: Double?
        var syncedLyrics: String?
        var lyricsfile: String?
        var hasWordSync: Bool?

        var lyrics: Lyrics? {
            ((hasWordSync == true ? lyricsfile.flatMap(Lyrics.init(lyricsfile:)) : nil) ?? syncedLyrics.flatMap(Lyrics.init(lrc:)))?.withRests
        }

        func fits(title: String, artist: String, duration: TimeInterval, within tolerance: TimeInterval) -> Bool {
            guard let trackName, let artistName, let length = self.duration, abs(length - duration) <= tolerance else { return false }
            let artists = (Self.plain(artist), Self.plain(artistName))
            guard !artists.0.isEmpty, !artists.1.isEmpty else { return false }
            return Self.plain(title) == Self.plain(trackName) && (artists.0.contains(artists.1) || artists.1.contains(artists.0))
        }

        private static func plain(_ text: String) -> String {
            text.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: nil).filter { $0.isLetter || $0.isNumber }
        }
    }

    private var known: [URL: Lyrics?] = [:]
    private let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 10
        configuration.httpAdditionalHeaders = ["User-Agent": "NowPlayingLyrics/0.1"]
        return URLSession(configuration: configuration)
    }()

    func lyrics(title: String, artist: String?, album: String?, duration: TimeInterval?) async -> Lyrics? {
        // Videos rarely name an album, and often have an intro of their own.
        guard let artist, let album, let duration, !title.isEmpty, !artist.isEmpty, !album.isEmpty, (1...3600).contains(duration) else { return nil }
        let length = String(Int(duration.rounded()))
        // Albums are named differently between services. Without one, the length has to agree even more.
        for (album, tolerance) in [(album, 2.0), (nil, 1.2)] {
            guard let url = Self.url(title: title, artist: artist, album: album, duration: length) else { return nil }
            if let found = known[url] {
                if let found { return found }
                continue
            }
            guard let (data, response) = try? await session.data(from: url), let status = (response as? HTTPURLResponse)?.statusCode else { return nil }
            // Busy or broken: ask again with another song, not now.
            guard status == 200 || status == 404 else { return nil }
            let record = status == 200 ? try? JSONDecoder().decode(Record.self, from: data) : nil
            let found = record.flatMap { $0.fits(title: title, artist: artist, duration: duration, within: tolerance) ? $0.lyrics : nil }
            known[url] = .some(found)
            if let found { return found }
        }
        return nil
    }

    static func url(title: String, artist: String, album: String?, duration: String?) -> URL? {
        var parts = URLComponents(string: "https://lrclib.net/api/get")
        parts?.queryItems = [("track_name", title), ("artist_name", artist), ("album_name", album), ("duration", duration)]
            .compactMap { name, value in value.map { URLQueryItem(name: name, value: $0) } }
        // A plus sign would otherwise be read as a space.
        let query = parts?.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        parts?.percentEncodedQuery = query
        return parts?.url
    }
}
