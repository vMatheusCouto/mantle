import AppKit
import SwiftUI
import Synchronization
import Testing
@testable import MediaFeature

@MainActor
/// One after another, as drawing would hold up the ones that measure time.
@Suite(.serialized) struct LyricsTests {
    @Test func readsLinesInOrder() throws {
        let lyrics = try #require(Lyrics(lrc: "[ar:Someone]\n[00:12.50] Second\r\n[00:01.00][01:02.25] First, again\n[00:20.00]\nno time"))
        #expect(lyrics.lines.map(\.time) == [1, 12.5, 20, 62.25])
        #expect(lyrics.lines[1].text == "Second" && lyrics.lines[2].text.isEmpty)
        #expect(lyrics.index(at: 0) == nil && lyrics.index(at: 12.5) == 1 && lyrics.index(at: 500) == 3)
        #expect(Lyrics(lrc: "just words") == nil && Lyrics(lrc: "[00:01.00]") == nil)
    }

    @Test func asksForOneExactSong() throws {
        let url = try #require(LyricsFinder.url(title: "A & B + C", artist: "D/E", album: nil, duration: "200"))
        #expect(url.absoluteString == "https://lrclib.net/api/get?track_name=A%20%26%20B%20%2B%20C&artist_name=D/E&duration=200")
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["LYRICS_ONLINE"] != nil))
    func findsOnlyTheSameRecording() async {
        let finder = LyricsFinder()
        let found = await finder.lyrics(title: "Yellow", artist: "Coldplay", album: "Parachutes", duration: 267)
        print("LYRICS lines", found?.lines.count ?? 0, "with words", found?.lines.count { !$0.words.isEmpty } ?? 0)
        #expect(found != nil)
        #expect(await finder.lyrics(title: "Yellow", artist: "Coldplay", album: nil, duration: 267) == nil, "A video names no album")
        #expect(await finder.lyrics(title: "Yellow", artist: "Coldplay", album: "Parachutes", duration: 1900) == nil, "Another length")
    }

    @Test @MainActor func lyricsHaveToFitTheRecording() {
        #expect(LockScreen.hasLyrics("com.apple.Music") && LockScreen.hasLyrics("com.spotify.client"))
        #expect(!LockScreen.hasLyrics("com.apple.Safari") && !LockScreen.hasLyrics("com.google.Chrome") && !LockScreen.hasLyrics(nil))
        let record = LyricsFinder.Record(trackName: "Café del Mar", artistName: "Someone", duration: 200)
        #expect(record.fits(title: "Cafe Del Mar", artist: "Someone, Another", duration: 201.4, within: 2))
        #expect(!record.fits(title: "Cafe Del Mar", artist: "Someone", duration: 203, within: 2))
        #expect(!record.fits(title: "Cafe Del Mar (Live)", artist: "Someone", duration: 200, within: 2))
        #expect(!record.fits(title: "Cafe Del Mar", artist: "Nobody", duration: 200, within: 2))
    }

    static let sung = """
    version: '1.0'
    metadata:
      title: Song
    lines:
    - text: 'Don''t go'
      start_ms: 1000
      end_ms: 3000
      words:
      - text: 'Don''t '
        start_ms: 1000
      - text: "go"
        start_ms: 1500
        end_ms: 2900
    - text: Stay
      start_ms: 9000
      end_ms: 10000
      words:
      - text: 'Stay'
        start_ms: 9000
    plain: |
      Don't go
    """

    /// Pictures are taken in the middle of its held word.
    static let long = "lines:\n- text: The evening light is staying here\n  start_ms: 1000\n  end_ms: 9000\n  words:\n" + [
        ("The ", 1000, 1300), ("evening ", 1300, 2200), ("light ", 2200, 3200), ("is ", 3200, 3500), ("staying ", 3500, 6000), ("here", 6000, 9000),
    ].map { "  - text: '\($0.0)'\n    start_ms: \($0.1)\n    end_ms: \($0.2)" }.joined(separator: "\n") + "\n- text: and nobody wants to go\n  start_ms: 9500\n  end_ms: 12000"

    @Test func readsTheWordsOfNetEase() throws {
        let yrc = """
        {"t":0,"c":[{"tx":"作词: "},{"tx":"Someone"}]}
        [0,1000](0,1000,0) 作曲 : Someone
        [1000,900](1000,300,0)Written (1300,300,0)by(1600,300,0)：Someone
        [8970,2040](8970,240,0)You (9210,240,0)know (9450,300,0)tal(9750,400,0)king
        [11430,900](11430,500,0)Hello (11930,400,0)again
        """
        let found = try #require(NetEase.lyrics(in: .init(yrc: .init(lyric: yrc))))
        let sung = found.lines.filter { !$0.text.isEmpty }
        #expect(sung.map(\.text) == ["You know talking", "Hello again"])
        #expect(sung[0].time == 8.97 && sung[0].words.map(\.text) == ["You", "know", "tal", "king"])
        #expect(sung[0].words.map(\.isLast) == [false, false, true, true])
        let long = "[00:00.00]Someone - Song\n[00:00.10]Written by：Someone\n[00:01.00]吉他：Someone\n[00:08.00]First\n[00:09.00]男：Second\n[00:10.00]合唱：Third\n[00:12.00]制作人：Someone"
        #expect(NetEase.lyrics(in: .init(lrc: .init(lyric: long)))?.lines.filter { !$0.text.isEmpty }.map(\.text) == ["First", "男：Second", "合唱：Third"])
        // Lines alone, if there are no words.
        let lrc = "[00:00.00] 作词 : Someone\n[00:08.00]You know\n[00:11.00]Hello"
        #expect(NetEase.lyrics(in: .init(lrc: .init(lyric: lrc), yrc: .init(lyric: "")))?.lines.filter { !$0.text.isEmpty }.map(\.text) == ["You know", "Hello"])
        #expect(NetEase.lyrics(in: .init(lrc: .init(lyric: ""))) == nil)
        #expect(NetEase.lyrics(in: .init(lrc: .init(lyric: "[00:00.00] 作曲 : Someone\n[00:01.00]纯音乐，请欣赏"))) == nil)
    }

    @Test(.serialized, arguments: [false, true]) func asksNetEaseOnlyIfAllowed(isAllowed: Bool) async {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [TwoServices.self]
        TwoServices.hosts.withLock { $0 = [] }
        let finder = LyricsFinder(configuration: configuration, retryDelay: .zero)
        let found = await finder.lyrics(title: "Song", artist: "Someone", album: "Album", duration: 200, asksNetEase: isAllowed)
        #expect((found != nil) == isAllowed)
        #expect(TwoServices.hosts.withLock { $0.contains("music.163.com") } == isAllowed)
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["LYRICS_ONLINE"] != nil))
    func findsRealSongsOnNetEase() async throws {
        let finder = LyricsFinder()
        for (title, artist, length) in [("Blinding Lights", "The Weeknd", 200.0), ("Real", "Tritonal, Evalyn", 202.9), ("Uptown Funk (feat. Bruno Mars)", "Mark Ronson, Bruno Mars", 269.1), ("Get Lucky", "Daft Punk, Pharrell Williams, Nile Rodgers", 369), ("Yellow", "Coldplay", 266)] {
            let lyrics = await finder.searchNetEase(title: title, artist: artist, duration: length)
            print("NETEASE", title, lyrics?.lines.count ?? 0, lyrics?.lines.count { !$0.words.isEmpty } ?? 0, lyrics?.lines.prefix(3).map(\.text) ?? [])
            #expect(lyrics != nil, "\(title)")
            try await Task.sleep(for: .seconds(1))
        }
    }

    @Test func asksABusyServiceOnceMore() async {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [BusyService.self]
        let finder = LyricsFinder(configuration: configuration, retryDelay: .milliseconds(10))
        let found = await finder.lyrics(title: "Song", artist: "Someone", album: "Album", duration: 200)
        #expect(found?.lines.contains { $0.text == "Hello" } == true)
        #expect(BusyService.count.withLock { $0 } == 2)
    }

    @Test func readsTheTimeOfEveryWord() throws {
        let lyrics = try #require(Lyrics(lyricsfile: Self.sung))
        #expect(lyrics.lines.map(\.text) == ["Don't go", "", "Stay"], "The gap becomes a pause")
        #expect(lyrics.lines[0].words == [
            .init(time: 1, end: 1.5, text: "Don't", isLast: false), .init(time: 1.5, end: 2.9, text: "go", isLast: true),
        ])
        #expect(lyrics.lines[2].words.first?.end == 10)
        #expect(Lyrics(lyricsfile: "lines:\n- text: 'goes\n    on'\n  start_ms: 1") == nil)
        #expect(Lyrics(lyricsfile: "lines:\n- text: Only a line\n  start_ms: 1") == nil)
    }

    @Test func wordsShareTheTimeOfTheirLine() throws {
        let lyrics = try #require(Lyrics(lrc: "[00:10.00] I remember you\n[00:12.00] now\n[00:30.00] end"))
        let words = lyrics.words(of: 0)
        #expect(words.map(\.text) == ["I", "remember", "you"] && words[0].time == 10)
        #expect(zip(words, words.dropFirst()).allSatisfy { abs($0.end - $1.time) < 0.001 })
        #expect((words.last?.end ?? 99) < 12, "Done before the next line")
        #expect(words[1].end - words[1].time > words[0].end - words[0].time)
        #expect((lyrics.words(of: 1).last?.end ?? 99) < 13, "A rest does not stretch the word")
    }

    @Test func glidesWithoutCorners() {
        for curve in [{ Glide.value($0, response: 0.13) }, { Glide.bump($0, peak: 0.4) }] as [(Double) -> Double] {
            let path = stride(from: -0.2, through: 6, by: 1.0 / 60).map(curve), steps = zip(path, path.dropFirst()).map { $1 - $0 }
            #expect(path[0] == 0 && path.allSatisfy { (0...1.0001).contains($0) })
            #expect(zip(steps, steps.dropFirst()).allSatisfy { abs($1 - $0) < 0.03 })
        }
        #expect(Glide.value(0.7, response: 0.13) > 0.95)
    }

    /// Measures time, which a shared Mac is too busy for.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["CI"] == nil))
    @MainActor func everyLineComesAtItsTurn() async throws {
        final class Log { var turns: [(line: Int?, late: Double)] = [] }
        let log = Log(), lyrics = Lyrics(lines: (1...8).map { .init(time: Double($0) * 0.4 + 0.3, text: "line \($0)") })
        func state(at position: Double) throws -> MediaState { MediaState(MediaMessage(title: "Song", isPlaying: true, duration: 100, elapsed: position))! }
        func view(_ state: MediaState) -> some View {
            LyricClock(lyrics: lyrics, state: state) { active in
                Color.clear.onChange(of: active, initial: true) {
                    log.turns.append((active, active.map { state.position(at: .now) + 0.3 - lyrics.lines[$0].time } ?? 0))
                }
            }
        }
        // Never ordered in, so nothing appears on screen.
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 50, height: 50), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let start = try state(at: 0), host = NSHostingView(rootView: view(start))
        window.contentView = host
        try await Task.sleep(for: .seconds(1.5))
        // The player corrects its position in between.
        host.rootView = view(try state(at: start.position(at: .now) + 0.05))
        try await Task.sleep(for: .seconds(2.2))
        #expect(log.turns.map(\.line) == [nil, 0, 1, 2, 3, 4, 5, 6, 7], "Each one, and the last as well")
        #expect(log.turns.allSatisfy { $0.late < 0.12 }, "\(log.turns.map(\.late))")
    }

    @Test func theWaveFollowsTheKicks() throws {
        let meter = SoundMeter()
        meter.prepare(rate: 44100)
        var path: [(time: Double, height: Double)] = []
        for block in 0..<700 {
            let end = Double((block + 1) * 512) / 44100
            let samples = (0..<512).map { index -> Float in
                let time = Double(block * 512 + index) / 44100, since = time.truncatingRemainder(dividingBy: 0.5)
                return Float(0.1 * sin(2 * .pi * 55 * time) + 0.7 * exp(-since / 0.07) * sin(2 * .pi * 62 * since))
            }
            samples.withUnsafeBufferPointer { meter.measure($0, channels: 1, at: end) }
            let levels = try #require(meter.levels(at: end))
            path.append((end, RestLine.height(0, at: 4, of: 20, now: levels, earlier: levels)))
        }
        for beat in 8..<15 {
            let time = Double(beat) * 0.5
            let top = try #require(path.filter { $0.time > time && $0.time < time + 0.2 }.map(\.height).max())
            let bottom = try #require(path.filter { $0.time > time + 0.35 && $0.time < time + 0.5 }.map(\.height).min())
            #expect(top > 0.6 && bottom < 0.3, "\(time): \(top) \(bottom)")
        }
        let steps = zip(path, path.dropFirst()).map { $1.height - $0.height }
        print("WAVE jump", zip(steps, steps.dropFirst()).map { abs($1 - $0) }.max() ?? 0)
        #expect(zip(steps, steps.dropFirst()).dropFirst(20).allSatisfy { abs($1 - $0) < 0.06 }, "Keeps its speed")
    }

    @Test func silenceIsNotHeard() {
        let meter = SoundMeter()
        meter.prepare(rate: 44100)
        let silence = [Float](repeating: 0, count: 512)
        for block in 0..<50 { silence.withUnsafeBufferPointer { meter.measure($0, channels: 1, at: Double(block) * 0.0116) } }
        #expect(meter.levels(at: 0.58) == nil)
    }

    @Test func aRestIsAWaveBetweenDots() {
        for step in 0...RestLine.middle {
            let path = stride(from: 0.0, through: 8, by: 1.0 / 60).map { RestLine.height(step, at: $0, of: 8, now: nil, earlier: nil) }
            #expect(path.first == 0 && path.last == 0, "Dots at both ends")
            #expect(path.allSatisfy { (0...1).contains($0) } && (path.max() ?? 0) > 0.35)
        }
    }

    /// Where the first letter is, in points, as the light passes it.
    @MainActor private func path(hold: Double) throws -> [Double] {
        let words = [Lyrics.Word(time: 0, end: 0.3 + hold, text: "n", isLast: false), .init(time: 0.3 + hold, end: 1 + hold, text: "................", isLast: true)]
        return try stride(from: -0.4, through: 2, by: 1.0 / 60).map { position in
            let view = SungLine.text(words).font(.system(size: 46, weight: .bold)).foregroundStyle(.white)
                .textRenderer(SungRenderer(words: words, position: position, fontSize: 46, isStill: false))
                .padding(20).background(.black)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            let image = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
            var sum = 0.0, moment = 0.0
            for y in 0..<image.pixelsHigh {
                for x in 40..<92 {
                    let value = Double(image.colorAt(x: x, y: y)?.redComponent ?? 0)
                    sum += value
                    moment += value * Double(y)
                }
            }
            return moment / sum / 2
        }
    }

    @Test @MainActor func lettersRiseWithoutJumps() throws {
        for hold in [0.0, 2] {
            let path = try path(hold: hold), steps = zip(path, path.dropFirst()).map { $1 - $0 }
            print("RISE", hold, "total", path[0] - (path.last ?? 0), "jump", zip(steps, steps.dropFirst()).map { abs($1 - $0) }.max() ?? 0, "back", steps.max() ?? 0)
            #expect(zip(steps, steps.dropFirst()).allSatisfy { abs($1 - $0) < 0.1 }, "The curve itself reaches 0.07, and snapping to pixels 0.5")
            #expect(steps.allSatisfy { $0 < 0.02 }, "Never back down")
        }
    }

    @Test func aHeldWordIsOneWave() {
        func word(_ length: Double) -> Lyrics.Word { .init(time: 10, end: 10 + length, text: "slowly", isLast: true) }
        for length in [1.8, 2.5, 4] {
            let timing = LetterTiming(word(length), count: 6)
            for time in stride(from: 10 + length * 0.2, to: 10 + length * 0.75, by: 0.02) {
                let moving = (0..<6).filter { (0.01...0.99).contains(Glide.value(time - timing.start(of: Double($0)), response: timing.response)) }
                #expect(moving.count >= 2, "A stop at \(time - 10) of \(length)")
            }
            #expect(Glide.value(10 + length + 0.3 - timing.start(of: 5), response: timing.response) > 0.9, "Late")
        }
        // Quick words stay as they are.
        #expect(LetterTiming(word(0.4), count: 6).response == LetterTiming.quickest)
    }

    @Test @MainActor func clicksOnTheSongStayWithThePlayer() {
        let area = LockPlayer.songArea(on: NSRect(x: 0, y: 0, width: 1470, height: 956))
        #expect(area.contains(NSPoint(x: 320, y: 230)), "Its buttons")
        #expect(!area.contains(NSPoint(x: 735, y: 90)) && !area.contains(NSPoint(x: 1100, y: 400)), "Password and lyrics")
        let alone = LockPlayer.songArea(on: NSRect(x: 0, y: 0, width: 1470, height: 956), isAlone: true)
        #expect(alone.contains(NSPoint(x: 735, y: 230)) && !alone.contains(NSPoint(x: 735, y: 90)))
    }

    /// The cover on its way to the small block and back. Behind the desktop
    /// picture, as glass is only drawn in a window on screen.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["LOCK_GLASS"] != nil), arguments: ["art", "photo"])
    @MainActor func photographsTheCoverAlone(name: String) async throws {
        let folder = try #require(ProcessInfo.processInfo.environment["LOCK_GLASS"]), media = MediaModule.sample()
        media.demonstrate(title: "Blue Hour", artist: "Mantle", cover: try name == "photo" ? photo() : Data(contentsOf: URL(filePath: "Sources/SetupFeature/Resources/cover.jpg")), elapsed: 20, duration: 192)
        let lock = LockScreen.sample(media: media, lyrics: ""), frame = NSRect(x: 0, y: 0, width: 1470, height: 956)
        lock.isAlone = true
        let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.level = .init(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) - 10)
        window.ignoresMouseEvents = true
        window.contentView = NSHostingView(rootView: ZStack { LockWallpaper(lock: lock); LockPlayer(lock: lock) }.environment(\.colorScheme, .dark))
        window.setFrame(frame, display: true)
        window.orderBack(nil)
        try await Task.sleep(for: .seconds(2.5))
        let shot = Process()
        shot.executableURL = URL(filePath: "/usr/sbin/screencapture")
        shot.arguments = ["-x", "-o", "-l", String(window.windowNumber), folder + "/alone-\(name).png"]
        try shot.run()
        while shot.isRunning { try await Task.sleep(for: .milliseconds(5)) }
        window.close()
    }

    /// A square of the desktop picture, as covers are often photos.
    @MainActor private func photo() throws -> Data {
        let image = try #require(NSImage(contentsOfFile: "/System/Library/CoreServices/DefaultDesktop.heic")?.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let square = try #require(image.cropping(to: CGRect(x: image.width / 2 - image.height / 4, y: image.height / 6, width: image.height * 3 / 4, height: image.height * 3 / 4)))
        return try #require(NSBitmapImageRep(cgImage: square).representation(using: .jpeg, properties: [:]))
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["LOCK_GLASS"] != nil))
    @MainActor func photographsTheWayToTheSmallPlayer() async throws {
        let folder = try #require(ProcessInfo.processInfo.environment["LOCK_GLASS"]), media = MediaModule.sample()
        media.demonstrate(title: "Blue Hour", artist: "Mantle", cover: try Data(contentsOf: URL(filePath: "Sources/SetupFeature/Resources/cover.jpg")), elapsed: 20, duration: 192)
        let lock = LockScreen(media: media), frame = NSRect(x: 0, y: 0, width: 1470, height: 956)
        lock.lyrics = Lyrics(lrc: "[00:01.00] and nobody turned on the light\n[00:21.00] The light comes down slowly and it stays\n[00:27.00] Blue hour, hold me here\n[00:32.00] until the city falls asleep")
        let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.level = .init(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) - 10)
        window.ignoresMouseEvents = true
        window.contentView = NSHostingView(rootView: ZStack {
            LinearGradient(colors: [.orange, .pink, .indigo, .teal], startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()
            LockPlayer(lock: lock)
        }.environment(\.colorScheme, .dark))
        window.setFrame(frame, display: true)
        window.orderBack(nil)
        func shoot(_ name: String) async throws {
            let shot = Process()
            shot.executableURL = URL(filePath: "/usr/sbin/screencapture")
            shot.arguments = ["-x", "-o", "-l", String(window.windowNumber), folder + "/\(name).png"]
            try shot.run()
            while shot.isRunning { try await Task.sleep(for: .milliseconds(5)) }
        }
        try await Task.sleep(for: .seconds(1.5))
        for (name, isMini) in [("in", true), ("out", false)] {
            for step in 0..<4 {
                lock.isMini = isMini
                try await Task.sleep(for: .milliseconds([10, 90, 190, 1200][step]))
                try await shoot("\(name)\(step)")
                guard step < 3 else { continue }
                lock.isMini = !isMini
                try await Task.sleep(for: .seconds(1))
            }
        }
        window.close()
    }

    @Test func everyRestHasALine() throws {
        let lyrics = try #require(Lyrics(lrc: "[00:12.00] First words\n[00:14.00]\n[00:15.00] Second words\n[00:30.00] Third words\n[00:32.00]\n[00:40.00] Last words\n[00:44.00]")).withRests
        #expect(lyrics.lines.map(\.text) == ["", "First words", "Second words", "", "Third words", "", "Last words"])
        #expect(lyrics.lines[0].time == 0 && lyrics.lines[3].time > 15.5 && lyrics.lines[3].time < 19)
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["LOCK_PICTURES"] != nil))
    func draws() async throws {
        let folder = try #require(ProcessInfo.processInfo.environment["LOCK_PICTURES"])
        let cover = try Data(contentsOf: URL(filePath: "Sources/SetupFeature/Resources/cover.jpg"))
        let media = MediaModule.sample()
        media.demonstrate(title: "Blue Hour", artist: "Mantle", cover: cover, elapsed: 19, duration: 192)
        try await Task.sleep(for: .seconds(0.5))
        let words = ["The evening came in through the door", "and nobody turned on the light", "", "Hold me", "counting colors on the floor", "The light comes down slowly and it stays a little longer", "Blue hour, hold me here", "until the city falls asleep", "Blue hour, hold me here", "a little more"]
        let lyrics = Lyrics(lrc: words.enumerated().map { "[00:\(String(format: "%02d", $0.offset * 5 + 1)).00] \($0.element)" }.joined(separator: "\n"))
        UserDefaults.standard.set(false, forKey: "showsOnLockScreen")
        for (name, position, lyrics) in [("rest", 11.5, lyrics), ("arrival", 16.5, lyrics), ("long", 26.5, lyrics), ("chorus", 41.5, lyrics), ("none", 20, nil), ("words", 2.0, Lyrics(lyricsfile: Self.long))] {
            media.demonstrate(title: "Blue Hour", artist: "Mantle", cover: cover, elapsed: position, duration: 192)
            let lock = LockScreen(media: media)
            lock.lyrics = lyrics?.withRests
            // Never ordered in, so nothing appears on screen.
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1470, height: 956), styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            let content = NSHostingView(rootView: ZStack {
                LockWallpaper(lock: lock)
                LockPlayer(lock: lock)
            }.environment(\.colorScheme, .dark))
            content.sizingOptions = []
            window.contentView = content
            content.frame = NSRect(x: 0, y: 0, width: 1470, height: 956)
            for _ in 0..<12 {
                content.layoutSubtreeIfNeeded()
                try await Task.sleep(for: .milliseconds(200))
            }
            let image = try #require(content.bitmapImageRepForCachingDisplay(in: content.bounds))
            content.cacheDisplay(in: content.bounds, to: image)
            try image.representation(using: .png, properties: [:])?.write(to: URL(filePath: folder + "/lock-\(name).png"))
        }
    }

    @Test func theSongDecidesTheMood() throws {
        let lyrics = try #require(Lyrics(lrc: "[00:08.00] Hold me\n[00:09.00] through a night that goes on\n[00:14.00]\n[00:20.00] Stay\n[00:22.00] Stay\n[00:24.00] something longer than most other lines in the song"))
        let moods = lyrics.moods
        #expect(moods[0].isArrival && !moods[1].isArrival && moods[3].isArrival && !moods[4].isArrival)
        #expect(moods[2].isResting && !moods[1].isResting)
        #expect(moods[0].size > moods[1].size && moods[1].size > moods[5].size)
        #expect(moods[0].pace < moods[1].pace)
        #expect(moods[1].light == 0 && moods[3].light > 0 && moods[4].light > moods[3].light)
    }

    @Test func colorsStayWhereTheyAreOnTheCover() throws {
        let blue = CoverPalette.RGB(0.15, 0.25, 0.45), yellow = CoverPalette.RGB(0.95, 0.85, 0.1)
        // Yellow only in the lower left corner.
        let pixels = (0..<1024).map { $0 / 32 > 23 && $0 % 32 < 8 ? yellow : blue }
        let palette = try #require(CoverPalette(pixels: pixels))
        #expect(palette.grid[6].x > palette.grid[6].z, "The corner is yellow")
        #expect(palette.grid.enumerated().allSatisfy { $0.offset == 6 || $0.element.z > $0.element.x }, "And only the corner")
        #expect(palette.accent.z > palette.accent.x, "The light has the color of the cover, not of a detail")
        #expect(palette.grid.allSatisfy { $0.max() <= 0.63 }, "White words stay readable")
        #expect(CoverPalette(pixels: Array(repeating: .zero, count: 1024)) != nil)
    }
}

/// Refuses the first request and answers the next.
private final class BusyService: URLProtocol {
    static let count = Mutex(0)

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        let isBusy = Self.count.withLock { $0 += 1; return $0 == 1 }
        let body = #"{"trackName":"Song","artistName":"Someone","duration":200,"syncedLyrics":"[00:01.00] Hello"}"#
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: isBusy ? 503 : 200, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

/// Only the second service knows the song.
private final class TwoServices: URLProtocol {
    static let hosts = Mutex<Set<String>>([])

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        let url = request.url!, isSecond = url.host() == "music.163.com"
        _ = Self.hosts.withLock { $0.insert(url.host() ?? "") }
        let body = url.path().hasSuffix("lyric") ? #"{"lrc":{"lyric":"[00:01.00]Hello\n[00:03.00]Again"}}"#
            : #"{"result":{"songs":[{"id":1,"name":"Song (Live)","artists":[{"name":"Someone"}],"duration":200000},{"id":2,"name":"Song","artists":[{"name":"Someone"}],"duration":200400}]}}"#
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: isSecond ? 200 : 404, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}
