import Foundation

struct Lyrics: Equatable, Sendable {
    struct Word: Equatable, Sendable {
        let time: TimeInterval
        let end: TimeInterval
        let text: String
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

    func index(at position: TimeInterval) -> Int? { lines.lastIndex { $0.time <= position } }
}

/// Finds lyrics on LRCLIB, a free database, and on NetEase if the user turned
/// that on.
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
    private let session: URLSession
    private let retryDelay: Duration

    init(configuration: URLSessionConfiguration = .ephemeral, retryDelay: Duration = .seconds(3)) {
        configuration.timeoutIntervalForRequest = 10
        configuration.httpAdditionalHeaders = ["User-Agent": "NowPlayingLyrics/0.1"]
        configuration.httpCookieStorage = nil
        session = URLSession(configuration: configuration)
        self.retryDelay = retryDelay
    }

    func lyrics(title: String, artist: String?, album: String?, duration: TimeInterval?, asksNetEase: Bool = false) async -> Lyrics? {
        // Videos rarely name an album, and often have an intro of their own.
        guard let artist, let album, let duration, !title.isEmpty, !artist.isEmpty, !album.isEmpty, (1...3600).contains(duration) else { return nil }
        if let found = await searchLRCLIB(title: title, artist: artist, album: album, duration: duration) { return found }
        return asksNetEase && !Task.isCancelled ? await searchNetEase(title: title, artist: artist, duration: duration) : nil
    }

    func searchNetEase(title: String, artist: String, duration: TimeInterval) async -> Lyrics? {
        guard let search = NetEase.searchURL(title: title, artist: artist) else { return nil }
        let key = search.appending(queryItems: [URLQueryItem(name: "length", value: String(Int(duration.rounded())))])
        if let found = known[key] { return found }
        guard let (data, _) = await ask(search) else { return nil }
        let songs = (try? JSONDecoder().decode(NetEase.Search.self, from: data))?.result?.songs ?? []
        var found: Lyrics?
        // The same recording is often there more than once, not always with lyrics.
        for song in songs.filter({ $0.record.fits(title: title, artist: artist, duration: duration, within: 1.2) }).prefix(3) where found == nil {
            guard let url = NetEase.lyricsURL(of: song.id), let (data, _) = await ask(url) else { return nil }
            found = (try? JSONDecoder().decode(NetEase.Answer.self, from: data)).flatMap(NetEase.lyrics)
        }
        // It sometimes answers with songs that have nothing to do with the search, so a miss may not be one.
        if found != nil { known[key] = .some(found) }
        return found
    }

    private func searchLRCLIB(title: String, artist: String, album: String, duration: TimeInterval) async -> Lyrics? {
        let length = String(Int(duration.rounded()))
        // Albums are named differently between services. Without one, the length has to agree even more.
        for (album, tolerance) in [(album, 2.0), (nil, 1.2)] {
            guard let url = Self.url(title: title, artist: artist, album: album, duration: length) else { return nil }
            if let found = known[url] {
                if let found { return found }
                continue
            }
            guard let (data, status) = await ask(url) else { return nil }
            let record = status == 200 ? try? JSONDecoder().decode(Record.self, from: data) : nil
            let found = record.flatMap { $0.fits(title: title, artist: artist, duration: duration, within: tolerance) ? $0.lyrics : nil }
            known[url] = .some(found)
            if let found { return found }
        }
        return nil
    }

    /// Nil if the service is busy or broken, even a moment later.
    private func ask(_ url: URL) async -> (data: Data, status: Int)? {
        for isLast in [false, true] {
            if let (data, response) = try? await session.data(from: url),
               let status = (response as? HTTPURLResponse)?.statusCode, status == 200 || status == 404 { return (data, status) }
            if !isLast { try? await Task.sleep(for: retryDelay) }
            if Task.isCancelled { return nil }
        }
        return nil
    }

    static func url(title: String, artist: String, album: String?, duration: String?) -> URL? {
        url("https://lrclib.net/api/get", [("track_name", title), ("artist_name", artist), ("album_name", album), ("duration", duration)])
    }

    static func url(_ address: String, _ items: [(String, String?)]) -> URL? {
        var parts = URLComponents(string: address)
        parts?.queryItems = items.compactMap { name, value in value.map { URLQueryItem(name: name, value: $0) } }
        // A plus sign would otherwise be read as a space.
        let query = parts?.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        parts?.percentEncodedQuery = query
        return parts?.url
    }
}
