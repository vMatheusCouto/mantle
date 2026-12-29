import Foundation

extension MediaModule {
    /// Shows a song as another app would play it. Never started, so it reads
    /// and controls nothing.
    public static func sample() -> MediaModule {
        MediaModule(helper: .init(script: URL(filePath: "/"), library: URL(filePath: "/")))
    }

    public func demonstrate(title: String, artist: String, cover: Data?, elapsed: Double, duration: Double) {
        receive(MediaUpdate(players: [MediaMessage(
            title: title, artist: artist, isPlaying: true, duration: duration, elapsed: elapsed, artwork: cover
        )]))
    }
}
