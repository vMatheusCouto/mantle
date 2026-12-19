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
        media.receive(song(at: 60, playing: true, on: now), now: now)
        #expect(media.focused?.isSeeking == false && abs(position() - 60) < 0.5)
        // A player that never jumps wins in the end.
        media.send(.seek(90))
        media.releaseSeek()
        #expect(abs(position() - 60) < 0.5)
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
