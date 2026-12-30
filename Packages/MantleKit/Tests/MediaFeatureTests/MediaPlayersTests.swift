import AppKit
import MantleCore
import Testing
@testable import MediaFeature

@MainActor
struct MediaPlayersTests {
    private let start = Date(timeIntervalSinceReferenceDate: 1000)

    private func module(stay: MediaStay = .fiveMinutes) throws -> MediaModule {
        let settings = MantleSettings(defaults: try #require(UserDefaults(suiteName: "mantle.tests.\(UUID().uuidString)")))
        settings.mediaStay = stay
        return MediaModule(helper: .init(script: URL(filePath: "/"), library: URL(filePath: "/")), settings: settings)
    }

    private func player(_ id: String, playing: Bool, current: Bool = false, bundle: String? = nil) -> MediaMessage {
        MediaMessage(id: id, bundle: bundle, isCurrent: current, title: "Song \(id)", isPlaying: playing, pid: 1)
    }

    /// However long a busy Mac takes.
    private func wait(until condition: () -> Bool) async throws {
        for _ in 0..<600 where !condition() { try await Task.sleep(for: .milliseconds(50)) }
        #expect(condition())
    }

    @Test func pausedMediaStaysForAsLongAsChosen() throws {
        let media = try module()
        media.receive(MediaUpdate(players: [player("a", playing: true, current: true)]), now: start)
        #expect(media.compactPriority == .normal)
        media.receive(MediaUpdate(players: [player("a", playing: false, current: true)]), now: start)
        #expect(media.compactPriority == .background)
        media.expire(now: start + 299)
        #expect(media.compactPriority == .background)
        media.expire(now: start + 301)
        #expect(media.compactPriority == nil)
        // The panel still offers to continue.
        #expect(media.state != nil)
    }

    @Test(arguments: [(MediaStay.none, false), (.always, true)])
    func stayHasNoLimitOrNoTime(stay: MediaStay, stays: Bool) throws {
        let media = try module(stay: stay)
        media.receive(MediaUpdate(players: [player("a", playing: true)]), now: start)
        media.receive(MediaUpdate(players: [player("a", playing: false)]), now: start)
        media.expire(now: start + 1_000_000)
        #expect((media.compactPriority != nil) == stays)
    }

    @Test func pausedMediaStaysWhenItsAppForgetsIt() throws {
        let media = try module()
        var running: Set<String> = ["web", "music"]
        media.isRunning = { running.contains($0) }
        func receive(_ players: MediaMessage...) { media.receive(MediaUpdate(players: players), now: start) }
        receive(player("a", playing: true, current: true, bundle: "web"))
        receive(player("a", playing: false, current: true, bundle: "web"))
        receive()
        #expect(media.state?.track.title == "Song a" && media.compactPriority == .background)
        // Nothing answers the controls, so the panel offers to open the app.
        #expect(!media.canControl)

        // Something else plays, and it steps back.
        receive(player("m", playing: true, current: true, bundle: "music"))
        #expect(media.focused?.id == "m" && media.choices.count == 2)
        receive()
        #expect(media.focused?.id == "a")

        // Back under another name, without the old one beside it.
        receive(player("b", playing: true, current: true, bundle: "web"))
        #expect(media.players.map(\.id) == ["b"])
        receive(player("b", playing: false, current: true, bundle: "web"))
        receive()
        media.expire(now: start + 299)
        #expect(media.state != nil)
        media.expire(now: start + 301)
        #expect(media.state == nil)

        receive(player("a", playing: true, bundle: "web"))
        receive(player("a", playing: false, bundle: "web"))
        receive()
        running = []
        media.expire(now: start)
        #expect(media.players.isEmpty)
    }

    @Test func mediaClosedWhilePlayingLeaves() throws {
        let media = try module()
        media.isRunning = { _ in true }
        media.receive(MediaUpdate(players: [player("a", playing: true, bundle: "web")]), now: start)
        media.receive(MediaUpdate(), now: start)
        #expect(media.players.isEmpty)
    }

    @Test func mediaPausedBeforeMantleOpenedStaysAway() throws {
        let media = try module()
        media.receive(MediaUpdate(players: [player("a", playing: false, current: true)]), now: start)
        #expect(media.compactPriority == nil)
    }

    @Test func choosingKeepsTheOrderAndEndsWithThePlayer() throws {
        let media = try module()
        let both = [player("a", playing: true), player("b", playing: true, current: true)]
        media.receive(MediaUpdate(players: both), now: start)
        #expect(media.focused?.id == "b" && media.choices.map(\.id) == ["a", "b"])
        media.choose("a")
        media.receive(MediaUpdate(players: both.reversed()), now: start)
        #expect(media.focused?.id == "a" && media.choices.map(\.id) == ["a", "b"])
        media.receive(MediaUpdate(players: [both[1]]), now: start)
        #expect(media.focused?.id == "b" && media.choices.isEmpty)
    }

    @Test func aPlayerThatStartsTakesOverFromAPausedChoice() throws {
        let media = try module()
        media.receive(MediaUpdate(players: [player("a", playing: true), player("b", playing: false)]), now: start)
        media.choose("a")
        media.receive(MediaUpdate(players: [player("a", playing: false), player("b", playing: false)]), now: start)
        #expect(media.focused?.id == "a")
        media.receive(MediaUpdate(players: [player("a", playing: false), player("b", playing: true)]), now: start)
        #expect(media.focused?.id == "b")
    }

    @Test func offersAtMostThreePlayersWithTheFocusedOne() throws {
        let media = try module()
        media.receive(MediaUpdate(players: ["a", "b", "c", "d"].map { player($0, playing: true, current: $0 == "d") }), now: start)
        #expect(media.choices.map(\.id) == ["a", "b", "d"])
    }

    @Test func controlsOnlyPlayersItCanReach() throws {
        let media = try module()
        media.receive(MediaUpdate(players: [
            player("web", playing: true, bundle: "com.apple.Safari"),
            player("music", playing: true, bundle: "com.apple.Music"),
            player("now", playing: true, current: true),
        ]), now: start)
        #expect(media.canControl)
        media.choose("music")
        #expect(media.canControl)
        media.choose("web")
        #expect(!media.canControl)
    }

    private func song(at elapsed: Double, playing: Bool, on date: Date) -> MediaUpdate {
        MediaUpdate(players: [MediaMessage(
            id: "a", isCurrent: true, title: "Song", isPlaying: playing, duration: 100, elapsed: elapsed,
            timestamp: date.timeIntervalSinceReferenceDate, pid: 7
        )])
    }

    @Test func theBarStaysWhereItWasPut() throws {
        let media = try module(), now = Date.now
        var sent: [MediaCommand] = []
        media.deliver = { command, _ in sent.append(command) }
        func position() -> Double { media.state?.position(at: now) ?? -1 }
        media.receive(song(at: 10, playing: true, on: now), now: now)
        media.send(.seek(60))
        #expect(sent == [.seek(60)] && abs(position() - 60) < 0.5)
        // A report from before the jump.
        media.receive(song(at: 10, playing: true, on: now), now: now)
        #expect(abs(position() - 60) < 0.5)
        media.receive(song(at: 60, playing: true, on: .now))
        #expect(media.focused?.isSeeking == false && abs(position() - 60) < 0.5)
        // A player that never jumps wins in the end.
        media.send(.seek(90))
        media.releaseSeek()
        #expect(abs(position() - 60) < 0.5)
    }

    @Test func pausingShowsAtOnceAndOnlyOnce() async throws {
        let media = try module(), now = Date.now
        media.deliver = { _, _ in }
        media.receive(song(at: 10, playing: true, on: now), now: now)
        media.send(.toggle)
        #expect(media.state?.isPlaying == false && media.focused != nil)
        // From before the click, then the answer, then a straggler.
        for playing in [true, false, true] {
            media.receive(song(at: 10, playing: playing, on: now), now: now)
            #expect(media.state?.isPlaying == false)
        }
        media.receive(song(at: 10, playing: false, on: now), now: now)
        // Changing one's mind right away.
        media.send(.toggle)
        #expect(media.state?.isPlaying == true)
        media.receive(song(at: 10, playing: true, on: now), now: now)
        try await wait { media.focused?.awaited == nil }
        #expect(media.state?.isPlaying == true)
        media.receive(song(at: 10, playing: false, on: now), now: now)
        #expect(media.state?.isPlaying == false)
    }

    @Test(arguments: [true, false]) func theTimeStaysWhenPausing(fromMantle: Bool) async throws {
        let media = try module(), started = Date.now.addingTimeInterval(-19)
        media.deliver = { _, _ in }
        media.receive(song(at: 10, playing: true, on: started))
        if fromMantle { media.send(.toggle) }
        func position() -> Double { media.state?.position(at: .now) ?? -1 }
        // Paused, with the position from 19 seconds ago, and then the right one.
        media.receive(song(at: 10, playing: false, on: started))
        #expect(media.state?.isPlaying == false && abs(position() - 29) < 0.3)
        media.receive(song(at: 29.1, playing: false, on: .now))
        #expect(abs(position() - 29) < 0.3)
        try await Task.sleep(for: .seconds(1.1))
        #expect(media.state?.isPlaying == false && abs(position() - 29) < 0.3)
        // And on again, first with an old report.
        if fromMantle { media.send(.toggle) }
        media.receive(song(at: 29.1, playing: true, on: .now))
        #expect(media.state?.isPlaying == true && abs(position() - 29.1) < 0.3)
    }

    @Test func aJumpSurvivesPausingAndPlaying() async throws {
        let media = try module(), started = Date.now.addingTimeInterval(-19)
        media.deliver = { _, _ in }
        func position() -> Double { media.state?.position(at: .now) ?? -1 }
        let before = song(at: 10, playing: true, on: started)
        media.receive(before)
        media.send(.seek(60))
        media.receive(before)
        media.send(.toggle)
        // Both from before the jump.
        media.receive(song(at: 10, playing: false, on: started))
        media.receive(before)
        #expect(media.state?.isPlaying == false && abs(position() - 60) < 0.3)
        media.send(.toggle)
        media.receive(before)
        #expect(media.state?.isPlaying == true && abs(position() - 60) < 0.3)
        let landed = Date.now
        media.receive(song(at: 60, playing: true, on: landed))
        try await wait { media.focused?.awaited == nil && media.focused?.isSeeking == false }
        media.receive(before)
        #expect(media.state?.isPlaying == true && abs(position() - 60 - Date.now.timeIntervalSince(landed)) < 0.3)
    }

    @Test func thePlayerItselfHasTheLastWord() async throws {
        let media = try module(), started = Date.now.addingTimeInterval(-19)
        media.deliver = { _, _ in }
        let asked = Date.now
        media.locate = { _, _ in (60.5, asked) }
        func error() -> Double { abs((media.state?.position(at: .now) ?? 0) - 60.5 - Date.now.timeIntervalSince(asked)) }
        var message = song(at: 10, playing: true, on: started)
        message.players[0].bundle = "com.apple.Music"
        message.players[0].pid = 1
        media.receive(message)
        media.send(.seek(60))
        // Never reports the jump.
        media.receive(message)
        try await wait { media.focused?.isSeeking == false }
        #expect(error() < 0.3)
        media.receive(message)
        #expect(error() < 0.3)
    }

    @Test func theTimeNeverTicksBack() {
        let steady = SteadyPosition()
        #expect(steady.next(112.1, isPlaying: true) == 112.1)
        #expect(steady.next(111.8, isPlaying: true) == 112.1)
        #expect(steady.next(112.9, isPlaying: false) == 112.1)
        #expect(steady.next(112.4, isPlaying: true) == 112.4)
        // Real jumps still count.
        #expect(steady.next(30, isPlaying: false) == 30)
    }

    @Test func aPlayerThatIgnoresTheClickWinsInTheEnd() async throws {
        let media = try module(), now = Date.now
        media.deliver = { _, _ in }
        media.receive(song(at: 10, playing: true, on: now), now: now)
        media.send(.toggle)
        #expect(media.state?.isPlaying == false)
        for _ in 0..<80 where media.state?.isPlaying == false { try await Task.sleep(for: .milliseconds(100)) }
        #expect(media.state?.isPlaying == true && media.focused?.pausedAt == nil)
    }

    @Test func aFinishedSongPlaysAgainBeforeItJumps() throws {
        let media = try module(), now = Date.now
        var sent: [MediaCommand] = []
        media.deliver = { command, _ in sent.append(command) }
        media.receive(song(at: 100, playing: false, on: now), now: now)
        media.send(.seek(40))
        #expect(sent == [.play])
        media.receive(song(at: 0, playing: true, on: now), now: now)
        #expect(sent == [.play, .seek(40)])
        #expect(abs((media.state?.position(at: now) ?? 0) - 40) < 0.5)
    }

    @Test func coversComeBackWithTheirTrack() async throws {
        let media = try module()
        let cover = NSImage(size: NSSize(width: 8, height: 8), flipped: false) { NSColor.red.setFill(); $0.fill(); return true }
        var song = player("a", playing: true, current: true)
        song.artwork = cover.tiffRepresentation
        media.receive(MediaUpdate(players: [song]), now: start)
        for _ in 0..<200 where media.artwork == nil { try await Task.sleep(for: .milliseconds(10)) }
        #expect(media.artwork != nil)
        var ad = player("a", playing: true, current: true)
        ad.title = "Ad"
        media.receive(MediaUpdate(players: [ad]), now: start)
        #expect(media.artwork == nil)
        // The player no longer sends the cover.
        song.artwork = nil
        media.receive(MediaUpdate(players: [song]), now: start)
        #expect(media.artwork != nil)
        // Even after it closed and opened again.
        media.receive(MediaUpdate(), now: start)
        media.receive(MediaUpdate(players: [song]), now: start)
        #expect(media.artwork != nil)
    }

    @Test func commandsNameTheirPlayer() {
        #expect(MediaCommand.toggle.line(for: 42) == "toggle 42\n")
        #expect(MediaCommand.seek(1.5).line(for: 42) == "seek 42 1.5\n")
        let event = PlayerControl.event(for: .seek(12), bundle: "com.apple.Music", target: .null())
        #expect(event.paramDescriptor(forKeyword: 0x6461_7461)?.doubleValue == 12)
        #expect(event.paramDescriptor(forKeyword: 0x2D2D_2D2D)?.descriptorType == 0x6F62_6A20)
    }

    /// Runs the real helper, so both sides must agree on the format. Needs a
    /// player that is open, and the paths of the script and the library.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["MANTLE_NOW_PLAYING"] != nil))
    func understandsTheHelper() async throws {
        let paths = try #require(ProcessInfo.processInfo.environment["MANTLE_NOW_PLAYING"]).split(separator: ":").map { URL(filePath: String($0)) }
        let media = MediaModule(helper: .init(script: paths[0], library: paths[1]))
        media.start()
        defer { media.stop() }
        for _ in 0..<50 where media.artwork == nil { try await Task.sleep(for: .milliseconds(100)) }
        for player in media.players { print("LIVE \(player.name ?? player.id), playing \(player.state.isPlaying), current \(player.isCurrent), cover \(player.artwork != nil)") }
        #expect(media.state != nil && media.artwork != nil)
        #expect(media.players.filter(\.isCurrent).count == 1)
    }
}
