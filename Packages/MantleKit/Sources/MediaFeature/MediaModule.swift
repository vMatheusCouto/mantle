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

    /// In the order they appeared, so they never trade places.
    private(set) var players: [MediaPlayer] = []
    /// Picked by the user. Otherwise the notch follows what plays.
    private var chosenID: String?
    /// Apps the user did not allow Mantle to control.
    private var refusedBundles: Set<String> = []
    static let maximumChoices = 3

    /// The player the notch shows.
    var focused: MediaPlayer? {
        players.first { $0.id == chosenID }
            ?? players.first { $0.isCurrent && $0.state.isPlaying }
            ?? players.first { $0.state.isPlaying }
            ?? players.filter(\.isRecent).max { ($0.pausedAt ?? .distantPast) < ($1.pausedAt ?? .distantPast) }
            ?? players.first(where: \.isCurrent)
            ?? players.first
    }
    var state: MediaState? { focused?.state }
    var artwork: CGImage? { focused?.artwork }
    var tint: Color { focused?.tint ?? .primary }

    /// Players to pick from. Empty if there is nothing to choose.
    var choices: [MediaPlayer] {
        let focusedID = focused?.id
        func rank(_ player: MediaPlayer) -> Int { player.id == focusedID ? 0 : player.state.isPlaying ? 1 : 2 }
        let live = players.filter { $0.isLive || $0.id == focusedID }
        guard live.count > 1 else { return [] }
        let kept = Set(live.enumerated().sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }
            .prefix(Self.maximumChoices).map(\.element.id))
        return live.filter { kept.contains($0.id) }
    }

    private let settings: MantleSettings?
    /// Recent covers, as players may drop theirs while a track goes on.
    @ObservationIgnored private var covers: [(track: MediaState.Track, artwork: CGImage, tint: Color)] = []
    private static let maximumCovers = 12
    private static let seekTimeout: Duration = .seconds(2)
    @ObservationIgnored private var seeking: Task<Void, Never>?
    /// Passes commands to the current player.
    @ObservationIgnored lazy var deliver: (MediaCommand, Int32) -> Void = { [weak self] in self?.helper?.send($0, to: $1) }
    @ObservationIgnored private var expiry: Task<Void, Never>?
    @ObservationIgnored private var decoding: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private let location: NowPlayingHelperLocation
    @ObservationIgnored private var helper: NowPlayingHelper?
    @ObservationIgnored private var listening: Task<Void, Never>?

    public init(helper location: NowPlayingHelperLocation, settings: MantleSettings? = nil) {
        self.location = location
        self.settings = settings
    }

    /// Paused media gives way to anything that is happening.
    public var compactPriority: ActivityPriority? {
        guard let focused else { return nil }
        return focused.state.isPlaying ? .normal : focused.isRecent ? .background : nil
    }
    public var compactLeading: some View { ArtworkView(artwork: artwork, icon: focused?.icon, size: 22) }
    public var compactTrailing: some View { PlayingIndicator(isPlaying: state?.isPlaying ?? false, tint: tint) }
    public var expanded: some View { MediaPanel(module: self) }
    public var hasSideControls: Bool { !choices.isEmpty }
    public var sideControls: some View { PlayerPicker(module: self) }

    public func start() {
        guard listening == nil else { return }
        observeStay()
        listening = Task { [weak self, location] in
            // Restarts after a crash, but gives up if the helper never works.
            var failures = 0
            while !Task.isCancelled, failures < 5 {
                let helper = NowPlayingHelper(location: location)
                self?.helper = helper
                if let messages = try? helper.messages() {
                    for await update in messages {
                        failures = 0
                        self?.receive(update)
                    }
                }
                guard !Task.isCancelled else { break }
                helper.stop()
                self?.receive(MediaUpdate())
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
        receive(MediaUpdate())
    }

    func receive(_ update: MediaUpdate, now: Date = .now) {
        let old = Dictionary(players.map { ($0.id, $0) }) { first, _ in first }
        var new: [String: MediaPlayer] = [:]
        var order: [String] = []
        for message in update.players {
            guard let state = MediaState(message, now: now) else { continue }
            let id = message.id ?? "current"
            let isCurrent = message.isCurrent ?? true
            var player = old[id] ?? MediaPlayer(state, id: id, bundle: message.bundle, isCurrent: isCurrent)
            if old[id] == nil, let cover = covers.first(where: { $0.track == state.track }) {
                player.artwork = cover.artwork
                player.tint = cover.tint
            }
            if let previous = old[id]?.state {
                if previous.isPlaying, !state.isPlaying { player.pausedAt = now }
                if previous.track != state.track {
                    decoding.removeValue(forKey: id)?.cancel()
                    let cover = covers.first { $0.track == state.track }
                    player.artwork = cover?.artwork
                    player.tint = cover?.tint ?? .primary
                }
            }
            if state.isPlaying {
                player.pausedAt = nil
                // A player that starts takes over from one that is paused.
                if old[id]?.state.isPlaying != true, id != chosenID, !isPlaying(chosenID, in: update) { chosenID = nil }
            }
            player.reported = state
            let shown = player.state.position(at: now)
            if player.isSeeking, player.state.track == state.track, abs(state.position(at: now) - shown) > 2 {
                // Reported before the jump, so showing it would pull the bar back.
                player.state = state.moved(to: shown, at: now)
            } else {
                player.state = state
                player.isSeeking = player.resumesAt != nil && player.isSeeking
            }
            if state.isPlaying, let position = player.resumesAt {
                player.resumesAt = nil
                deliver(.seek(position), state.pid ?? 0)
            }
            player.isCurrent = isCurrent
            if new.updateValue(player, forKey: id) == nil { order.append(id) }
            if let data = message.artwork { decode(data, for: id, track: state.track) }
        }
        for id in old.keys where new[id] == nil { decoding.removeValue(forKey: id)?.cancel() }
        let known = players.map(\.id).filter { new[$0] != nil }
        players = (known + order.filter { old[$0] == nil }).compactMap { new[$0] }
        expire(now: now)
    }

    private func isPlaying(_ id: String?, in update: MediaUpdate) -> Bool {
        update.players.contains { ($0.id ?? "current") == id && $0.isPlaying == true }
    }

    /// Lets go of players paused for long enough, and sleeps until the next one.
    func expire(now: Date = .now) {
        expiry?.cancel()
        let stay = (settings?.mediaStay ?? .fiveMinutes).seconds
        var next: TimeInterval?
        for index in players.indices {
            var isRecent = false
            if let pausedAt = players[index].pausedAt {
                let rest = stay.map { $0 - now.timeIntervalSince(pausedAt) } ?? .infinity
                isRecent = rest > 0
                if isRecent, rest.isFinite { next = min(next ?? rest, rest) }
            }
            if players[index].isRecent != isRecent { players[index].isRecent = isRecent }
        }
        if let chosenID, !players.contains(where: { $0.id == chosenID && $0.isLive }) { self.chosenID = nil }
        guard let next else { return }
        expiry = Task { [weak self] in
            try? await Task.sleep(for: .seconds(next), tolerance: .seconds(1))
            guard !Task.isCancelled else { return }
            self?.expire()
        }
    }

    private func observeStay() {
        withObservationTracking { _ = settings?.mediaStay } onChange: { [weak self] in
            Task { @MainActor in
                guard let self, self.listening != nil else { return }
                self.expire()
                self.observeStay()
            }
        }
    }

    private func decode(_ data: Data, for id: String, track: MediaState.Track) {
        decoding[id]?.cancel()
        decoding[id] = Task {
            let image = await Self.decode(data)
            let color = await Self.averageColor(of: image)
            guard !Task.isCancelled, let index = players.firstIndex(where: { $0.id == id }),
                  players[index].state.track == track else { return }
            guard let image else { return }
            let tint = color ?? .primary
            players[index].artwork = image
            players[index].tint = tint
            covers.removeAll { $0.track == track }
            covers.insert((track, image, tint), at: 0)
            covers.removeLast(max(0, covers.count - Self.maximumCovers))
        }
    }

    func choose(_ id: String) { chosenID = id }

    /// Whether the controls reach the player shown.
    var canControl: Bool {
        guard let focused else { return false }
        return focused.isCurrent || focused.bundle.map { PlayerControl.bundles.contains($0) && !refusedBundles.contains($0) } == true
    }

    func send(_ command: MediaCommand) {
        guard let focused else { return }
        let pid = focused.state.pid ?? 0
        guard canControl else { return }
        if case .seek(let position) = command { hold(position, for: focused.id) }
        if focused.isCurrent {
            if case .seek(let position) = command, focused.reported.hasEnded {
                if let index = players.firstIndex(where: { $0.id == focused.id }) { players[index].resumesAt = position }
                return deliver(.play, pid)
            }
            return deliver(command, pid)
        }
        guard pid > 0, let bundle = focused.bundle else { return }
        Task { if await !PlayerControl.send(command, to: bundle, pid: pid) { refusedBundles.insert(bundle) } }
    }

    /// Shows the new position at once, and gives the player time to follow.
    private func hold(_ position: TimeInterval, for id: String, now: Date = .now) {
        guard let index = players.firstIndex(where: { $0.id == id }) else { return }
        players[index].state = players[index].state.moved(to: position, at: now)
        players[index].isSeeking = true
        seeking?.cancel()
        seeking = Task { [weak self] in
            try? await Task.sleep(for: Self.seekTimeout)
            guard !Task.isCancelled else { return }
            self?.releaseSeek()
        }
    }

    /// Falls back to what players report, in case one refused to jump.
    func releaseSeek() {
        for index in players.indices where players[index].isSeeking {
            players[index].isSeeking = false
            players[index].resumesAt = nil
            players[index].state = players[index].reported
        }
    }

    func openPlayer() {
        guard let focused else { return }
        if let bundle = focused.bundle, let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) {
            NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
        } else if let pid = focused.state.pid {
            NSRunningApplication(processIdentifier: pid)?.activate()
        }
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
