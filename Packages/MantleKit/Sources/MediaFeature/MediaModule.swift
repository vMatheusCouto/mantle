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
    public let showsTabs = false
    public let contentHeight: CGFloat = 96

    private(set) var state: MediaState?
    private(set) var artwork: CGImage?
    /// Taken from the artwork, for the playing indicator.
    private(set) var tint: Color = .primary
    @ObservationIgnored private let location: NowPlayingHelperLocation
    @ObservationIgnored private var helper: NowPlayingHelper?
    @ObservationIgnored private var listening: Task<Void, Never>?
    @ObservationIgnored private var decoding: Task<Void, Never>?

    public init(helper location: NowPlayingHelperLocation) { self.location = location }

    public var compactPriority: ActivityPriority? { state?.isPlaying == true ? .normal : nil }
    public var compactLeading: some View { ArtworkView(artwork: artwork, size: 22, cornerRadius: 5) }
    public var compactTrailing: some View { PlayingIndicator(isPlaying: state?.isPlaying ?? false, tint: tint) }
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
            tint = .primary
        }
        state = new
        guard let data = message.artwork, let track = new?.track else { return }
        decoding?.cancel()
        decoding = Task {
            let image = await Self.decode(data)
            let color = await Self.averageColor(of: image)
            guard !Task.isCancelled, state?.track == track else { return }
            artwork = image
            tint = color ?? .primary
        }
    }

    func send(_ command: MediaCommand) { helper?.send(command) }

    func openPlayer() {
        guard let pid = state?.pid else { return }
        NSRunningApplication(processIdentifier: pid)?.activate()
    }

    /// Average colour, brightened so it stays readable on black.
    @concurrent private static func averageColor(of image: CGImage?) async -> Color? {
        guard let image, let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var pixel = [UInt8](repeating: 0, count: 4)
        let isDrawn = pixel.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(
                data: buffer.baseAddress,
                width: 1,
                height: 1,
                bitsPerComponent: 8,
                bytesPerRow: 4,
                space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            return true
        }
        guard isDrawn, let color = NSColor(
            srgbRed: CGFloat(pixel[0]) / 255,
            green: CGFloat(pixel[1]) / 255,
            blue: CGFloat(pixel[2]) / 255,
            alpha: 1
        ).usingColorSpace(.deviceRGB) else { return nil }
        return Color(
            hue: color.hueComponent,
            saturation: min(color.saturationComponent, 0.55),
            brightness: max(color.brightnessComponent, 0.8)
        )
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
