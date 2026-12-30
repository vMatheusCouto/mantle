import AppKit
import Observation
import os
import SwiftUI

/// The player, wallpaper and lyrics on the lock screen. Exists only while the
/// screen is locked and the display is on.
@MainActor
@Observable
public final class LockScreen {
    public var isOn: Bool {
        didSet {
            UserDefaults.standard.set(isOn, forKey: Self.key)
            guard isOn else { return stop() }
            start()
            if asksAtOnce { askForPosition() }
        }
    }

    var lyrics: Lyrics?
    /// Until it is known whether there are any.
    var isSearching = false
    /// The small player is open, in place of all the rest.
    var isMini = false
    /// The song has no lyrics, so the cover has the screen for itself.
    var isAlone = false
    /// Opened with a click, so it stays without lyrics too.
    @ObservationIgnored private var wasOpened = false
    /// The user is typing the password, or was a moment ago.
    @ObservationIgnored private var isAside = false
    /// The last time the player opened or shrank.
    @ObservationIgnored private var changedAt = Date.distantPast
    /// How far the player is ahead of what it told the system.
    private var drift: TimeInterval = 0
    /// Until a sound is heard.
    private(set) var delay: TimeInterval = 0
    /// What the user hears now, which is what the words follow.
    var heard: MediaState? {
        guard var state = media.state else { return nil }
        state.elapsed += drift - (state.isPlaying ? delay : 0)
        return state
    }
    /// For the wave where nobody sings.
    @ObservationIgnored let sound = SoundListener()
    @ObservationIgnored private var hasAskedForSound = false
    /// Just above the lock screen's own background.
    private static let depth: Int32 = 301

    let media: MediaModule
    private static let key = "showsOnLockScreen"
    @ObservationIgnored private var asksAtOnce = true
    @ObservationIgnored private let finder = LyricsFinder()
    @ObservationIgnored private var space: LockScreenSpace?
    @ObservationIgnored private var windows: [NSWindow] = []
    @ObservationIgnored private var player: NSWindow?
    @ObservationIgnored private var search: Task<Void, Never>?
    @ObservationIgnored private var searched: Song?
    @ObservationIgnored private var clock: Task<Void, Never>?
    @ObservationIgnored private var watch: Task<Void, Never>?
    @ObservationIgnored private var timed: MediaState?
    @ObservationIgnored private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    @ObservationIgnored private var isLocked = false

    public init(media: MediaModule) {
        self.media = media
        isOn = UserDefaults.standard.bool(forKey: Self.key)
        if isOn { start() }
    }

    /// Only to be shown in the app. Never locks, listens or searches.
    private init(media: MediaModule, lyrics: Lyrics?) {
        self.media = media
        self.lyrics = lyrics
        isAlone = lyrics == nil
        isOn = false
    }

    /// - Parameter lyrics: Lines with their times, as in an LRC file.
    public static func sample(media: MediaModule, lyrics: String) -> LockScreen {
        LockScreen(media: media, lyrics: Lyrics(lrc: lyrics))
    }

    /// Without a question from macOS now. It comes after the next unlock, if a
    /// song plays by then.
    public func turnOnQuietly() {
        asksAtOnce = false
        isOn = true
        asksAtOnce = true
    }

    /// Whether this version of macOS still lets windows over the lock screen.
    public static let isAvailable = LockScreenSpace() != nil

    private func start() {
        guard observers.isEmpty else { return }
        let system = DistributedNotificationCenter.default(), workspace = NSWorkspace.shared.notificationCenter
        observe(system, .init("com.apple.screenIsLocked")) { $0.isLocked = true; $0.show() }
        observe(system, .init("com.apple.screenIsUnlocked")) { $0.isLocked = false; $0.watch?.cancel(); $0.hide(); $0.askForPosition() }
        observe(workspace, NSWorkspace.screensDidSleepNotification) { $0.watch?.cancel(); $0.hide() }
        observe(workspace, NSWorkspace.screensDidWakeNotification) { if $0.isLocked { $0.show() } }
    }

    /// Lets macOS ask the user, if it never did. Not while locked, where the
    /// question could not be answered.
    private func askForPosition() {
        guard !isLocked, let player = media.focused, let bundle = player.bundle, let pid = player.state.pid else { return }
        Task {
            _ = await PlayerControl.position(of: bundle, pid: pid, asks: true)
            // The same for the sound, which macOS asks about when it is first heard.
            guard !hasAskedForSound, !isLocked, player.state.isPlaying else { return }
            hasAskedForSound = true
            sound.start(bundle: bundle, pid: pid)
            try? await Task.sleep(for: .seconds(1))
            if !isLocked { sound.stop() }
        }
    }

    private static let logger = Logger(subsystem: "io.github.vmatheuscouto.Mantle", category: "sync")

    private func stop() {
        observers.forEach { $0.removeObserver($1) }
        observers = []
        isLocked = false
        watch?.cancel()
        hide()
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name, _ act: @escaping @MainActor (LockScreen) -> Void) {
        observers.append((center, center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if let self { act(self) } }
        }))
    }

    private func show() {
        guard player == nil, media.state != nil, let screen = NSScreen.screens.first else { return }
        space = space ?? LockScreenSpace()
        guard let space else { return }
        // Opens up once there are lyrics. Without any, the lock screen stays as it is.
        isMini = true
        wasOpened = false
        isAside = false
        player = place(LockPlayer(lock: self), in: screen.frame, at: 400, isClickable: true, space: space)
        guard player != nil else { return hide() }
        observeTrack()
        watchTheUser(on: screen)
    }

    /// The wallpaper covers the password field, so all of this leaves as soon
    /// as the user types or clicks beside the player, and is back when nothing
    /// happens for a while. Reads only how long ago that was, never what.
    private func watchTheUser(on screen: NSScreen) {
        watch?.cancel()
        changedAt = .now
        watch = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(self?.isMini == false ? 80 : 200))
                guard !Task.isCancelled, let self, self.isLocked else { return }
                if self.media.state == nil {
                    if !self.isMini { self.fold() }
                    continue
                }
                // The keys that locked the screen do not count.
                let age = Date.now.timeIntervalSince(self.changedAt) - 0.6
                let hasTyped = age > 0 && Self.sinceLast(.keyDown) < age
                if !self.isMini {
                    let area = LockPlayer.songArea(on: screen.frame, isAlone: self.isAlone)
                    let hasClicked = age > 0 && Self.sinceLast(.leftMouseDown) < min(age, 0.2) && !area.contains(NSEvent.mouseLocation)
                    if hasTyped || hasClicked { self.isAside = true; self.fold() }
                } else if hasTyped {
                    self.isAside = true
                }
                guard self.isMini, self.lyrics != nil else { continue }
                let rest = min(Self.sinceLast(.keyDown), Self.sinceLast(.leftMouseDown), Self.sinceLast(.mouseMoved))
                if !self.isAside || rest > 12 { self.expand() }
            }
        }
    }

    /// Shrinks the player into a block and lets the lock screen through.
    private func fold() {
        let leaving = windows
        windows = []
        wasOpened = false
        isMini = true
        changedAt = .now
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.35
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            for window in leaving { window.animator().alphaValue = 0 }
        }, completionHandler: { MainActor.assumeIsolated { leaving.forEach { $0.close() } } })
    }

    /// The user wants to see the large player, with or without lyrics.
    func open() {
        expand()
        wasOpened = !isMini
    }

    private func expand() {
        guard isLocked, isMini, let space else { return }
        isMini = false
        isAside = false
        changedAt = .now
        showWallpaper(in: space)
    }

    /// The search is over, with lyrics or without.
    private func settle(_ found: Lyrics?) {
        lyrics = found
        isSearching = false
        isAlone = found == nil
        if found == nil, !isMini, !wasOpened { fold() }
    }

    private func showWallpaper(in space: LockScreenSpace) {
        for screen in NSScreen.screens {
            placeAll(LockWallpaper(lock: self), in: screen.frame, at: Self.depth, isClickable: false, space: space)
        }
    }

    private static func sinceLast(_ type: CGEventType) -> TimeInterval {
        CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: type)
    }

    private func hide() {
        player?.close()
        player = nil
        isMini = false
        windows.forEach { $0.close() }
        windows = []
        sound.stop()
        search?.cancel()
        searched = nil
        clock?.cancel()
        timed = nil
    }

    /// Asks the player for its position now and then, and at once after a
    /// jump, a pause or a new song.
    private func follow(_ player: MediaPlayer) {
        guard timed != player.state else { return }
        if timed?.track != player.state.track { drift = 0 }
        timed = player.state
        clock?.cancel()
        clock = Task { [weak self] in
            var wait = 0.2
            while !Task.isCancelled {
                self?.updateDelay()
                try? await Task.sleep(for: .seconds(wait))
                guard !Task.isCancelled else { return }
                if let bundle = player.bundle, let pid = player.state.pid, let found = await PlayerControl.position(of: bundle, pid: pid) {
                    guard !Task.isCancelled, let self else { return }
                    let drift = found.position - player.state.position(at: found.date)
                    Self.logger.notice("ahead by \(drift, format: .fixed(precision: 3)), output delay \(self.delay, format: .fixed(precision: 3)), report \(found.date.timeIntervalSince(player.state.measuredAt), format: .fixed(precision: 1)) s old")
                    // Tiny corrections would only make the words tremble, and huge ones belong to another song.
                    if abs(drift - self.drift) > 0.04, abs(drift) < 10 { self.drift = drift }
                }
                guard player.state.isPlaying else { return }
                wait = wait < 1 ? 1 : 5
            }
        }
    }

    private func updateDelay() {
        let found = SoundOutput.delay
        if abs(found - delay) > 0.01 { delay = found }
    }

    private func placeAll(_ view: some View, in frame: NSRect, at level: Int32, isClickable: Bool, space: LockScreenSpace) {
        if let panel = place(view, in: frame, at: level, isClickable: isClickable, space: space) { windows.append(panel) }
    }

    private func place(_ view: some View, in frame: NSRect, at level: Int32, isClickable: Bool, space: LockScreenSpace) -> NSPanel? {
        let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        // The password field keeps the keyboard.
        panel.becomesKeyOnlyIfNeeded = true
        // Left alone otherwise, so clicks pass where nothing is drawn.
        if !isClickable { panel.ignoresMouseEvents = true }
        let content = ClickableView(rootView: view.environment(\.colorScheme, .dark).environment(\.controlActiveState, .key))
        content.sizingOptions = []
        panel.contentView = content
        panel.setFrame(frame, display: true)
        panel.alphaValue = 0
        guard space.place(panel, at: level) else {
            panel.close()
            return nil
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.45
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
        }
        return panel
    }

    private func observeTrack() {
        let player = withObservationTracking { media.focused } onChange: { [weak self] in
            Task { @MainActor in
                guard let self, self.player != nil else { return }
                self.observeTrack()
            }
        }
        guard let player else { return }
        follow(player)
        // The length often comes a moment after the title.
        let song = Song(player: player.bundle, track: player.state.track, duration: player.state.duration?.rounded(), asksNetEase: media.settings?.asksNetEase ?? false)
        guard song != searched else { return }
        searched = song
        lyrics = nil
        isSearching = false
        sound.stop()
        search?.cancel()
        guard Self.hasLyrics(player.bundle) else { return settle(nil) }
        isSearching = true
        search = Task { [weak self, finder] in
            let track = song.track
            let found = await finder.lyrics(title: track.title, artist: track.artist, album: track.album, duration: player.state.duration, asksNetEase: song.asksNetEase)
            guard !Task.isCancelled, let self, self.searched == song else { return }
            self.settle(found)
            if found?.lines.contains(where: \.text.isEmpty) == true { self.sound.start(bundle: player.bundle, pid: player.state.pid) }
            Self.logger.notice("lyrics: \(found?.lines.count ?? 0) lines, \(found?.lines.count { !$0.words.isEmpty } ?? 0) with words, length \(player.state.duration ?? 0)")
        }
    }

    /// Only players of known recordings. A video can have the same song with
    /// another beginning, and the words would be out of time.
    static func hasLyrics(_ bundle: String?) -> Bool { bundle.map(PlayerControl.bundles.contains) ?? false }

    private struct Song: Equatable {
        let player: String?
        let track: MediaState.Track
        let duration: TimeInterval?
        let asksNetEase: Bool
    }
}

/// Answers the first click, as its window never becomes active.
private final class ClickableView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
