import AppKit
import ImageIO
import MantleCore
import Observation
import SwiftUI

@MainActor
@Observable
public final class MediaModule: NotchModule {
    public let id = "media"
    public let title: LocalizedStringResource = "Now Playing"
    public let symbolName = "music.note"

    private(set) var state: MediaState?
    private(set) var artwork: CGImage?
    @ObservationIgnored private let location: NowPlayingHelperLocation
    @ObservationIgnored private var helper: NowPlayingHelper?
    @ObservationIgnored private var listening: Task<Void, Never>?
    @ObservationIgnored private var decoding: Task<Void, Never>?

    public init(helper location: NowPlayingHelperLocation) { self.location = location }

    public var compactPriority: ActivityPriority? { state?.isPlaying == true ? .normal : nil }
    public var compactLeading: some View { ArtworkView(artwork: artwork, size: 22, cornerRadius: 5) }
    public var compactTrailing: some View { PlayingIndicator(isPlaying: state?.isPlaying ?? false) }
    public var expanded: some View { MediaPanel(module: self) }

    public func start() {
        guard listening == nil else { return }
        listening = Task { [weak self, location] in
            // Restarts after a crash, but gives up if the helper never works.
            var failures = 0
            while !Task.isCancelled, failures < 5 {
                let helper = NowPlayingHelper(location: location)
                self?.helper = helper
                if let messages = try? helper.messages() {
                    for await message in messages {
                        failures = 0
                        self?.receive(message)
                    }
                }
                guard !Task.isCancelled else { break }
                helper.stop()
                self?.receive(MediaMessage())
                failures += 1
                try? await Task.sleep(for: .seconds(1 << failures))
            }
        }
    }

    public func stop() {
        listening?.cancel()
        listening = nil
        helper?.stop()
        helper = nil
        receive(MediaMessage())
    }

    func receive(_ message: MediaMessage) {
        let new = MediaState(message)
        if new?.track != state?.track {
            decoding?.cancel()
            artwork = nil
        }
        state = new
        guard let data = message.artwork, let track = new?.track else { return }
        decoding?.cancel()
        decoding = Task {
            let image = await Self.decode(data)
            guard !Task.isCancelled, state?.track == track else { return }
            artwork = image
        }
    }

    func send(_ command: MediaCommand) { helper?.send(command) }

    func openPlayer() {
        guard let pid = state?.pid else { return }
        NSRunningApplication(processIdentifier: pid)?.activate()
    }

    @concurrent private static func decode(_ data: Data) async -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: 240,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
