import Foundation

/// One message from the helper. An empty message means nothing is playing.
struct MediaMessage: Decodable, Sendable, Equatable {
    var title: String?
    var artist: String?
    var album: String?
    var isPlaying: Bool?
    var duration: Double?
    var elapsed: Double?
    var rate: Double?
    var timestamp: Double?
    var pid: Int32?
    var artwork: Data?
}

struct MediaState: Sendable, Equatable {
    struct Track: Sendable, Hashable {
        var title: String
        var artist: String?
        var album: String?
    }

    var track: Track
    var isPlaying: Bool
    var duration: TimeInterval?
    var elapsed: TimeInterval
    var rate: Double
    var measuredAt: Date
    var pid: Int32?

    init?(_ message: MediaMessage, now: Date = .now) {
        guard let title = message.title, !title.isEmpty else { return nil }
        track = Track(title: title, artist: message.artist, album: message.album)
        isPlaying = message.isPlaying ?? false
        duration = message.duration.flatMap { $0 > 0 ? $0 : nil }
        elapsed = max(0, message.elapsed ?? 0)
        // Some players report a rate of zero while playing.
        rate = message.rate.flatMap { $0 > 0 ? $0 : nil } ?? 1
        measuredAt = message.timestamp.map(Date.init(timeIntervalSinceReferenceDate:)) ?? now
        pid = message.pid
    }

    /// Position derived from the last report, so playback needs no polling.
    func position(at date: Date) -> TimeInterval {
        let advanced = isPlaying ? elapsed + max(0, date.timeIntervalSince(measuredAt)) * rate : elapsed
        return min(advanced, duration ?? .infinity)
    }
}

/// Splits a byte stream into lines. Artwork makes single lines very long.
struct LineBuffer: Sendable {
    static let maximumLineLength = 32_000_000
    private var buffer = Data()

    mutating func append(_ data: Data) -> [Data] {
        var lines: [Data] = []
        var rest = data[...]
        while let newline = rest.firstIndex(of: 0x0A) {
            buffer.append(rest[..<newline])
            lines.append(buffer)
            buffer = Data()
            rest = rest[rest.index(after: newline)...]
        }
        buffer.append(rest)
        if buffer.count > Self.maximumLineLength { buffer = Data() }
        return lines
    }
}
