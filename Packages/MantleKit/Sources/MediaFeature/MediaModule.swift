import AppKit
import ImageIO
import MantleCore
import Observation
import SwiftUI

@MainActor
@Observable
public final class MediaModule: NotchModule, SwipeNavigable, GlowingModule {
    public let id = "media"
    public let title: LocalizedStringResource = "Now Playing"
    public let symbolName = "music.note"

    /// In the order they appeared, so they never trade places.
    private(set) var players: [MediaPlayer] = []
    private var chosenID: String?
    private var refusedBundles: Set<String> = []
    static let maximumChoices = 3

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

    var choices: [MediaPlayer] {
        let focusedID = focused?.id
        func rank(_ player: MediaPlayer) -> Int { player.id == focusedID ? 0 : player.state.isPlaying ? 1 : 2 }
        let live = players.filter { $0.isLive || $0.id == focusedID }
        guard live.count > 1 else { return [] }
        let kept = Set(live.enumerated().sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }
            .prefix(Self.maximumChoices).map(\.element.id))
        return live.filter { kept.contains($0.id) }
    }

    let settings: MantleSettings?
    private let skip = Announcement<Bool>()
    let turn = SongTurn()
    let songGlow = SongGlow()
    /// Recent covers, as players may drop theirs while a track goes on.
    @ObservationIgnored private var covers: [(track: MediaState.Track, artwork: CGImage, tint: Color)] = []
    private static let maximumCovers = 12
    private static let seekTimeout: Duration = .seconds(2)
    @ObservationIgnored private var seeking: Task<Void, Never>?
    @ObservationIgnored private var flipping: Task<Void, Never>?
    @ObservationIgnored lazy var deliver: (MediaCommand, Int32) -> Void = { [weak self] in self?.helper?.send($0, to: $1) }
    @ObservationIgnored var locate: (String, Int32) async -> (position: TimeInterval, date: Date)? = { await PlayerControl.position(of: $0, pid: $1) }
    @ObservationIgnored var isRunning: (String) -> Bool = { !NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty }
    @ObservationIgnored private var quitting: NSObjectProtocol?
    @ObservationIgnored private var expiry: Task<Void, Never>?
    @ObservationIgnored private var decoding: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private let location: NowPlayingHelperLocation
    @ObservationIgnored private var helper: NowPlayingHelper?
    @ObservationIgnored private var listening: Task<Void, Never>?

    public init(helper location: NowPlayingHelperLocation, settings: MantleSettings? = nil) {
        self.location = location
        self.settings = settings
        observeCover()
    }

    public var compactPriority: ActivityPriority? {
        guard let focused else { return nil }
        return focused.state.isPlaying ? .normal : focused.isRecent ? .background : nil
    }
    public var hasGlow: Bool { artwork != nil && settings?.blursCover == true }
    public var glow: some View { SongGlowView(module: self) }

    public var compactLeading: some View { ArtworkView(artwork: artwork, icon: focused?.icon, size: 22) }
    public var compactTrailing: some View { SkipIndicator(isPlaying: state?.isPlaying ?? false, tint: tint, forward: skip.value) }
    public var expanded: some View { MediaPanel(module: self) }
    public var hasSideControls: Bool { !choices.isEmpty }
    public var sideControls: some View { PlayerPicker(module: self) }

    public func start() {
        guard listening == nil else { return }
        observeStay()
        quitting = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.expire() }
        }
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
        if let quitting { NSWorkspace.shared.notificationCenter.removeObserver(quitting) }
        quitting = nil
        receive(MediaUpdate())
        players.removeAll()
    }

    func receive(_ update: MediaUpdate, now: Date = .now) {
        let old = Dictionary(players.map { ($0.id, $0) }) { first, _ in first }
        var new: [String: MediaPlayer] = [:]
        var order: [String] = []
        for message in update.players {
            guard var state = MediaState(message, now: now) else { continue }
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
                if old[id]?.state.isPlaying != true, id != chosenID, !isPlaying(chosenID, in: update) { chosenID = nil }
            }
            let shown = player.state.position(at: now)
            let isSameTrack = player.state.track == state.track
            if !isSameTrack { player.touchedAt = nil }
            // Measured before the last click or jump, or paused with the position from when it last played.
            let isOutdated = isSameTrack && (player.touchedAt.map { state.measuredAt < $0 } ?? false
                || !state.isPlaying && state.elapsed == player.playedFrom)
            if state.isPlaying { player.playedFrom = state.elapsed }
            let raw = state
            if isOutdated { state = state.moved(to: shown, at: now) }
            player.reported = player.isSeeking ? raw : state
            if isOutdated {
                player.state = state
            } else if player.isSeeking, isSameTrack, abs(state.position(at: now) - shown) > 2 {
                // Reported before the jump, so showing it would pull the bar back.
                player.state = state.moved(to: shown, at: now)
            } else {
                player.state = state
                player.isSeeking = player.resumesAt != nil && player.isSeeking
            }
            if let awaited = player.awaited {
                if isSameTrack {
                    // May be from before the click, so neither the button nor the time follow it yet.
                    player.state = state.moved(to: shown, at: now)
                    player.state.isPlaying = awaited
                    player.pausedAt = awaited ? nil : old[id]?.pausedAt ?? now
                } else {
                    player.awaited = nil
                }
            }
            if state.isPlaying, let position = player.resumesAt {
                player.resumesAt = nil
                deliver(.seek(position), state.pid ?? 0)
            }
            player.isCurrent = isCurrent
            player.isGone = false
            if new.updateValue(player, forKey: id) == nil { order.append(id) }
            if let data = message.artwork { decode(data, for: id, track: state.track) }
        }
        let returned = Set(new.values.compactMap(\.bundle))
        for player in players where new[player.id] == nil {
            // Playing media that goes away was closed. Paused media may only have been forgotten.
            guard player.pausedAt != nil, !player.state.isPlaying, let bundle = player.bundle, !returned.contains(bundle) else { continue }
            var player = player
            player.isGone = true
            player.isCurrent = false
            player.awaited = nil
            player.isSeeking = false
            player.resumesAt = nil
            new[player.id] = player
        }
        for id in old.keys where new[id] == nil { decoding.removeValue(forKey: id)?.cancel() }
        let known = players.map(\.id).filter { new[$0] != nil }
        players = (known + order.filter { old[$0] == nil }).compactMap { new[$0] }
        expire(now: now)
    }

    private func isPlaying(_ id: String?, in update: MediaUpdate) -> Bool {
        update.players.contains { ($0.id ?? "current") == id && $0.isPlaying == true }
    }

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
        if players.contains(where: \.isGone) {
            players.removeAll { $0.isGone && !($0.isRecent && $0.bundle.map(isRunning) == true) }
        }
        if let chosenID, !players.contains(where: { $0.id == chosenID && $0.isLive }) { self.chosenID = nil }
        guard let next else { return }
        expiry = Task { [weak self] in
            try? await Task.sleep(for: .seconds(next), tolerance: .seconds(1))
            guard !Task.isCancelled else { return }
            self?.expire()
        }
    }

    private func observeCover() {
        let cover = withObservationTracking { hasGlow ? artwork : nil } onChange: { [weak self] in
            Task { @MainActor in self?.observeCover() }
        }
        songGlow.adopt(cover)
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

    var canControl: Bool {
        guard let focused else { return false }
        return focused.isCurrent || focused.bundle.map { PlayerControl.bundles.contains($0) && !refusedBundles.contains($0) } == true
    }

    func send(_ command: MediaCommand) {
        guard let focused else { return }
        let pid = focused.state.pid ?? 0
        guard canControl else { return }
        if case .seek(let position) = command { hold(position, for: focused.id) }
        if case .toggle = command { flip(focused.id) }
        if focused.isCurrent {
            if case .seek(let position) = command, focused.reported.hasEnded {
                if let index = players.firstIndex(where: { $0.id == focused.id }) { players[index].resumesAt = position }
                return deliver(.play, pid)
            }
            return deliver(command, pid)
        }
        guard pid > 0, let bundle = focused.bundle else { return }
        Task { if await !PlayerControl.send(command, to: bundle, pid: pid) {
            refusedBundles.insert(bundle)
            settle(focused.id)
        } }
    }

    private func flip(_ id: String, now: Date = .now) {
        guard let index = players.firstIndex(where: { $0.id == id }) else { return }
        let isPlaying = !players[index].state.isPlaying
        players[index].state = players[index].state.moved(to: players[index].state.position(at: now), at: now)
        players[index].state.isPlaying = isPlaying
        players[index].awaited = isPlaying
        players[index].touchedAt = now
        players[index].pausedAt = isPlaying ? nil : now
        expire(now: now)
        flipping?.cancel()
        flipping = Task { [weak self] in
            // Late reports from before the click may still come in after the first right one.
            try? await Task.sleep(for: .seconds(0.8))
            for _ in 0..<8 {
                guard !Task.isCancelled else { return }
                guard let player = self?.players.first(where: { $0.id == id }), let awaited = player.awaited,
                      player.reported.isPlaying != awaited else { break }
                try? await Task.sleep(for: .milliseconds(250))
            }
            guard !Task.isCancelled else { return }
            self?.settle(id)
            await self?.verify(id)
        }
    }

    private func settle(_ id: String, now: Date = .now) {
        guard let index = players.firstIndex(where: { $0.id == id }), let awaited = players[index].awaited else { return }
        players[index].awaited = nil
        if !players[index].isSeeking { players[index].state = players[index].reported }
        guard players[index].reported.isPlaying != awaited else { return }
        players[index].pausedAt = awaited ? now : nil
        expire(now: now)
    }

    private func hold(_ position: TimeInterval, for id: String, now: Date = .now) {
        guard let index = players.firstIndex(where: { $0.id == id }) else { return }
        players[index].state = players[index].state.moved(to: position, at: now)
        players[index].isSeeking = true
        players[index].touchedAt = now
        seeking?.cancel()
        seeking = Task { [weak self] in
            try? await Task.sleep(for: Self.seekTimeout)
            guard !Task.isCancelled else { return }
            await self?.verify(id)
            guard !Task.isCancelled else { return }
            self?.releaseSeek()
        }
    }

    /// Asks the player itself where it is, as its reports may leave out a jump.
    private func verify(_ id: String) async {
        guard let player = players.first(where: { $0.id == id }), let bundle = player.bundle, let pid = player.state.pid,
              let found = await locate(bundle, pid), !Task.isCancelled,
              let index = players.firstIndex(where: { $0.id == id }), players[index].awaited == nil,
              players[index].state.track == player.state.track, players[index].touchedAt == player.touchedAt else { return }
        players[index].isSeeking = players[index].resumesAt != nil
        guard abs(players[index].state.position(at: found.date) - found.position) > 0.5
            || abs(players[index].reported.position(at: found.date) - found.position) > 0.5 else { return }
        players[index].state = players[index].state.moved(to: found.position, at: found.date)
        players[index].reported = players[index].state
        players[index].touchedAt = found.date
    }

    /// Falls back to what players report, in case one refused to jump.
    func releaseSeek() {
        for index in players.indices where players[index].isSeeking {
            players[index].isSeeking = false
            players[index].resumesAt = nil
            players[index].state = players[index].reported
        }
    }

    public func swipe(forward: Bool) -> Bool {
        guard canControl else { return false }
        send(forward ? .next : .previous)
        skip.show(forward, for: .milliseconds(700))
        return true
    }

    public func drag(to offset: CGFloat) -> Bool { canControl && turn.move(to: offset) }

    public func endDrag(velocity: CGFloat) -> Bool {
        guard canControl, let track = state?.track else { return false }
        let wasFar = turn.isFar
        guard let forward = turn.release(velocity: velocity) else { return false }
        send(forward ? .next : .previous)
        turn.turn(forward: forward) { [weak self] in self?.state?.track != track }
        return !wasFar
    }

    func openPlayer() {
        guard let focused else { return }
        if let bundle = focused.bundle, let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) {
            NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
        } else if let pid = focused.state.pid {
            NSRunningApplication(processIdentifier: pid)?.activate()
        }
    }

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
            kCGImageSourceThumbnailMaxPixelSize: 800,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
