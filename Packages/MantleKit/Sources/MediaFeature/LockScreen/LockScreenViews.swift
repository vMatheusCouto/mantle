import MantleDesign
import SwiftUI

/// The colors of the cover, each near its place on it, flowing into each other
/// like ink. They darken
/// while nobody sings and light up with the words.
struct LockWallpaper: View {
    let lock: LockScreen
    @State private var palette: CoverPalette?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color.black
                if let palette {
                    ColorFlow(palette: palette, isPaused: reduceMotion || lock.media.state?.isPlaying != true, isSoft: lock.isAlone)
                        .id(palette.accent)
                        .transition(.opacity)
                    if let lyrics = lock.lyrics, let state = lock.heard {
                        LyricLight(lyrics: lyrics, state: state, color: CoverPalette.color(palette.accent))
                    }
                }
                if lock.isAlone, let artwork = lock.media.artwork {
                    let song = LockPlayer.Places(proxy.size, isAlone: true).song
                    CoverGlow(artwork: artwork, side: song.width)
                        .position(x: song.midX, y: song.minY + song.width / 2)
                        .transition(.opacity)
                    // Darker toward the edges, so the light seems to come from the cover.
                    EllipticalGradient(colors: [.clear, .black.opacity(0.42)], center: .init(x: 0.5, y: 0.42), startRadiusFraction: 0.25, endRadiusFraction: 0.75)
                }
                // Keeps the words readable over a bright cover.
                LinearGradient(colors: [.black.opacity(0.3), .black.opacity(0.12), .black.opacity(0.45)], startPoint: .top, endPoint: .bottom)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
            .animation(.smooth(duration: 0.8), value: lock.isAlone)
        }
        .ignoresSafeArea()
        .task(id: lock.media.artwork.map(ObjectIdentifier.init)) {
            let found = await CoverPalette.read(lock.media.artwork)
            guard !Task.isCancelled, let found, found != palette else { return }
            withAnimation(.smooth(duration: 1.8)) { palette = found }
        }
        .accessibilityHidden(true)
    }
}

/// Drawn small and seldom, since soft colors hide both. That keeps a picture
/// that moves for as long as the screen is locked cheap.
struct ColorFlow: View {
    let palette: CoverPalette
    let isPaused: Bool
    /// One haze of color, with nothing in it that takes the eye off the cover.
    var isSoft = false
    private static let size = CGSize(width: 240, height: 156)

    var body: some View {
        GeometryReader { proxy in
            TimelineView(.animation(minimumInterval: 1 / 20, paused: isPaused)) { context in
                mesh(at: context.date.timeIntervalSinceReferenceDate)
                    .frame(width: Self.size.width, height: Self.size.height)
                    .blur(radius: isSoft ? 24 : 0, opaque: true)
                    .drawingGroup()
                    .scaleEffect(x: proxy.size.width / Self.size.width, y: proxy.size.height / Self.size.height)
                    .frame(width: proxy.size.width, height: proxy.size.height)
            }
        }
    }

    func mesh(at time: TimeInterval) -> MeshGradient {
        func wave(_ speed: Double, _ phase: Double) -> Float { Float(sin(time * speed + phase)) }
        return MeshGradient(width: 3, height: 3, points: [
            [0, 0], [0.5 + wave(0.21, 0) * 0.22, 0], [1, 0],
            [0, 0.5 + wave(0.17, 1) * 0.25], [0.5 + wave(0.26, 2) * 0.27, 0.5 + wave(0.19, 4) * 0.27], [1, 0.5 + wave(0.23, 3) * 0.25],
            [0, 1], [0.5 + wave(0.18, 5) * 0.22, 1], [1, 1],
        ], colors: palette.grid.map(CoverPalette.color), smoothsColors: true)
    }
}

/// Light in the colors of the cover, falling from each of its sides onto what
/// is behind it. Drawn small, as nothing in it is sharp.
private struct CoverGlow: View {
    let artwork: CGImage
    let side: CGFloat
    private static let drawn: CGFloat = 60

    var body: some View {
        Image(decorative: artwork, scale: 1).resizable().interpolation(.medium)
            .frame(width: Self.drawn, height: Self.drawn)
            .saturation(1.35)
            .brightness(0.06)
            .blur(radius: 11)
            .padding(36)
            .drawingGroup()
            .scaleEffect(side * 1.26 / Self.drawn)
            .opacity(0.9)
    }
}

/// Darkness in a pause, then light behind the first words after it.
private struct LyricLight: View {
    let lyrics: Lyrics
    let state: MediaState
    let color: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let moods = lyrics.moods
        LyricClock(lyrics: lyrics, state: state) { index in
            let mood = index.map { moods[$0] } ?? .opening
            let light = mood.isArrival ? 1 : mood.light
            GeometryReader { proxy in
                ZStack {
                    Color.black.opacity(mood.isResting ? 0.42 : 0)
                        .animation(.smooth(duration: mood.isResting ? 2.4 : 0.5), value: mood.isResting)
                    EllipticalGradient(colors: [color.opacity(0.75), color.opacity(0.25), .clear], center: .center, endRadiusFraction: 0.5)
                        .frame(width: proxy.size.width * 1.1, height: proxy.size.height * 1.2)
                        .scaleEffect(light > 0 || reduceMotion ? 1 : 0.55)
                        .opacity(light * 0.58)
                        .position(x: proxy.size.width * 0.66, y: proxy.size.height * 0.45)
                        // Arrives with the voice, and leaves slowly.
                        .animation(light > 0 ? .easeOut(duration: 0.45) : .smooth(duration: 2.2), value: light)
                        .blendMode(.plusLighter)
                }
            }
        }
    }
}

/// A large cover with the song and its controls, beside the lyrics, or in
/// the middle if there are none. All of it can shrink into a small block above the
/// password field. There is only one cover, which travels between the two.
struct LockPlayer: View {
    let lock: LockScreen
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Where things are on a screen of this size, from its top left corner.
    struct Places {
        let song: CGRect
        let words: CGRect
        let block: CGRect

        init(_ size: CGSize, isAlone: Bool = false) {
            let top = size.height * 0.24, height = size.height * 0.56
            let side = min(height - 150, size.width * 0.27), margin = size.width * 0.09
            if isAlone {
                let side = min(size.height * 0.54, size.width * 0.4), height = side + 150
                song = CGRect(x: (size.width - side) / 2, y: (size.height - height) / 2 - size.height * 0.02, width: side, height: height)
            } else {
                song = CGRect(x: margin, y: top, width: side, height: height)
            }
            let start = margin + side + size.width * 0.07
            words = CGRect(x: start, y: top, width: size.width - start - margin * 0.7, height: height)
            block = CGRect(
                x: (size.width - LockBlock.size.width) / 2, y: size.height * 0.78 - LockBlock.size.height,
                width: LockBlock.size.width, height: LockBlock.size.height
            )
        }

        func cover(isSmall: Bool) -> CGRect {
            isSmall ? CGRect(x: block.minX + 11, y: block.midY - LockBlock.cover / 2, width: LockBlock.cover, height: LockBlock.cover)
                : CGRect(x: song.minX, y: song.minY, width: song.width, height: song.width)
        }
    }

    /// Where clicks are for the player, on a screen with its origin at the bottom.
    static func songArea(on screen: NSRect, isAlone: Bool = false) -> NSRect {
        let song = Places(screen.size, isAlone: isAlone).song
        return NSRect(x: screen.minX + song.minX, y: screen.maxY - song.maxY, width: song.width, height: song.height).insetBy(dx: -28, dy: -28)
    }

    private static let travel = Animation.spring(duration: 0.58, bounce: 0.1)

    var body: some View {
        GeometryReader { proxy in
            let places = Places(proxy.size, isAlone: lock.isAlone), isSmall = lock.isMini, cover = places.cover(isSmall: isSmall)
            if let state = lock.media.state {
                ZStack(alignment: .topLeading) {
                    LockBlock(lock: lock, state: state)
                        .modifier(Presence(isShown: isSmall, scale: 0.86))
                        .offset(x: places.block.minX, y: places.block.minY)
                    LockSong(lock: lock, state: state)
                        .frame(width: places.song.width)
                        .modifier(Presence(isShown: !isSmall, scale: 0.9))
                        .offset(x: places.song.minX, y: places.song.minY + places.song.width)
                    if !isSmall { beside(state, in: places.words) }
                    LockCover(artwork: lock.media.artwork, isPlaying: state.isPlaying, isSmall: isSmall, side: cover.width)
                        .position(x: cover.midX, y: cover.midY)
                        .allowsHitTesting(false)
                }
                .overlay(alignment: .bottom) {
                    Text("Touch ID or Enter Password")
                        .font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.6))
                        .padding(.bottom, proxy.size.height * 0.062)
                        .modifier(Presence(isShown: !isSmall, scale: 1))
                }
                .animation(Motion.resolved(Self.travel, reduceMotion: reduceMotion), value: isSmall)
                .animation(Motion.resolved(Self.travel, reduceMotion: reduceMotion), value: lock.isAlone)
            }
        }
        .ignoresSafeArea()
        .foregroundStyle(.white)
        .animation(.spring(duration: 0.9, bounce: 0.08), value: lock.lyrics)
    }

    @ViewBuilder private func beside(_ state: MediaState, in area: CGRect) -> some View {
        if let lyrics = lock.lyrics, let heard = lock.heard {
            LyricColumn(lock: lock, lyrics: lyrics, state: heard, fontSize: area.width / 0.507 * 0.031)
                .frame(width: area.width, height: area.height)
                .offset(x: area.minX, y: area.minY)
                .id(state.track)
                .transition(.opacity.combined(with: .offset(x: 60)))
        }
    }
}

/// Leaves and comes back without being taken away, so nothing starts anew.
private struct Presence: ViewModifier {
    let isShown: Bool
    let scale: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(isShown || reduceMotion ? 1 : scale)
            .opacity(isShown ? 1 : 0)
            .allowsHitTesting(isShown)
            .accessibilityHidden(!isShown)
    }
}

/// The name of the song and its controls, below the cover.
private struct LockSong: View {
    let lock: LockScreen
    let state: MediaState
    private var media: MediaModule { lock.media }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: state.track.title).font(.system(size: 22, weight: .bold))
                if let artist = state.track.artist ?? state.track.album {
                    Text(verbatim: artist).font(.system(size: 17, weight: .medium)).foregroundStyle(.white.opacity(0.65))
                }
            }
            .lineLimit(1)
            .padding(.top, 18)
            if let duration = state.duration {
                PlaybackBar(state: state, duration: duration) { media.send(.seek($0)) }
                    .allowsHitTesting(media.canControl)
                    .padding(.top, 10)
            }
            if media.canControl {
                HStack(spacing: 30) {
                    GlyphButton("Previous", symbol: "backward.fill", size: 24) { media.send(.previous) }
                    GlyphButton(state.isPlaying ? "Pause" : "Play", symbol: state.isPlaying ? "pause.fill" : "play.fill", size: 36) { media.send(.toggle) }
                    GlyphButton("Next", symbol: "forward.fill", size: 24) { media.send(.next) }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 10)
            }
        }
    }
}

/// Every line in one tall column that moves up as the song goes on. Lines
/// follow each other rather than moving as a block.
struct LyricColumn: View {
    let lock: LockScreen
    let lyrics: Lyrics
    let state: MediaState
    let fontSize: CGFloat
    private let words: [[Lyrics.Word]]
    @State private var heights: [Int: CGFloat] = [:]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(lock: LockScreen, lyrics: Lyrics, state: MediaState, fontSize: CGFloat) {
        self.lock = lock
        self.lyrics = lyrics
        self.state = state
        self.fontSize = fontSize
        words = lyrics.lines.indices.map(lyrics.words(of:))
    }


    var body: some View {
        let moods = lyrics.moods
        LyricClock(lyrics: lyrics, state: state) { active in
            GeometryReader { proxy in
                let tops = tops(for: active ?? 0)
                ZStack(alignment: .topLeading) {
                    ForEach(lyrics.lines.indices, id: \.self) { index in
                        line(index, active: active, mood: moods[index])
                            .frame(width: proxy.size.width, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                            .onGeometryChange(for: CGFloat.self, of: \.size.height) { heights[index] = $0 }
                            .offset(y: proxy.size.height * 0.3 + tops[index])
                            .animation(movement(index - (active ?? 0), pace: active.map { moods[$0].pace } ?? 1), value: active)
                    }
                }
            }
            .mask {
                LinearGradient(stops: [
                    .init(color: .clear, location: 0), .init(color: .black, location: 0.16),
                    .init(color: .black, location: 0.72), .init(color: .clear, location: 1),
                ], startPoint: .top, endPoint: .bottom)
                // Room for the glow and the letters that lean out.
                .padding(.horizontal, -30)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Lyrics")
    }

    @ViewBuilder private func line(_ index: Int, active: Int?, mood: LyricMood) -> some View {
        let distance = index - (active ?? -1), isActive = distance == 0
        let text = lyrics.lines[index].text, fontSize = fontSize * mood.size
        // The last words may still be sung when the next line moves in.
        let place: SungLine.Place = isActive || (active != nil && distance == -1) ? .now : distance < 0 ? .past : .next
        let start = lyrics.lines[index].time, end = lyrics.lines.indices.contains(index + 1) ? lyrics.lines[index + 1].time : start + 4
        Group {
            if text.isEmpty {
                RestLine(lock: lock, start: start, end: end, state: state, fontSize: fontSize, place: place)
            } else {
                SungLine(words: words[index], state: state, fontSize: fontSize, place: place)
            }
        }
        .font(.system(size: fontSize, weight: .bold))
        .tracking(-fontSize * 0.02)
        .lineSpacing(fontSize * 0.04)
        .shadow(color: .white.opacity(isActive ? 0.14 + mood.light * 0.3 : 0), radius: 20)
        .scaleEffect(isActive || reduceMotion ? 1 : distance > 0 ? 0.9 : 0.96, anchor: .leading)
        // Letters that wait are dim by themselves, so nothing flashes when their turn comes.
        .opacity(isActive ? 1 : distance < 0 ? 0.24 : max(1 - Double(distance) * 0.12, 0.3))
        .blur(radius: isActive || reduceMotion ? 0 : min(CGFloat(abs(distance)) * 0.9, 4))
        .padding(.bottom, self.fontSize * 0.55)
    }

    /// Where each line sits below the one being sung.
    private func tops(for active: Int) -> [CGFloat] {
        var tops: [CGFloat] = [], y: CGFloat = 0
        for index in lyrics.lines.indices {
            tops.append(y)
            y += heights[index] ?? fontSize * 1.75
        }
        let origin = tops.indices.contains(active) ? tops[active] : 0
        return tops.map { $0 - origin }
    }

    private func movement(_ distance: Int, pace: Double) -> Animation {
        guard !reduceMotion else { return .smooth(duration: 0.3) }
        // Every line follows the one above it, without a hard stop.
        return .smooth(duration: pace).delay(Double(min(max(distance, 0), 6)) * pace * 0.06)
    }
}
