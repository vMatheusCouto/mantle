import SwiftUI

/// How things on the lock screen move: like a spring without bounce, which
/// starts and ends without a corner.
enum Glide {
    /// From 0 to 1, `time` seconds after it began. Settles in about five
    /// times `response`.
    static func value(_ time: Double, response: Double) -> Double {
        guard time > 0 else { return 0 }
        guard time < response * 20 else { return 1 }
        let x = time / response
        return 1 - (1 + x) * exp(-x)
    }

    /// Up and down again, highest `peak` seconds after it began.
    static func bump(_ time: Double, peak: Double) -> Double {
        guard time > 0, time < peak * 20 else { return 0 }
        let x = time / peak
        return x * x * exp(2 - 2 * x)
    }

    static func eased(_ value: Double) -> Double {
        let x = min(max(value, 0), 1)
        return x * x * x * (x * (x * 6 - 15) + 10)
    }
}

/// A line whose letters light up and float up one after another, as they are
/// sung.
struct SungLine: View {
    enum Place { case past, now, next }

    let words: [Lyrics.Word]
    let state: MediaState
    let fontSize: CGFloat
    let place: Place
    /// Of the letters that are not sung yet.
    nonisolated static let dimmed = 0.4
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let text = text
        // Only the line being sung, and the one before until it is done.
        TimelineView(.animation(paused: place != .now || !state.isPlaying)) { context in
            text.textRenderer(SungRenderer(
                words: words, position: place == .next ? -.infinity : place == .past ? .infinity : state.position(at: context.date),
                fontSize: fontSize, isStill: reduceMotion
            ))
        }
    }

    /// One text, so it wraps and is spaced like any other.
    private var text: Text { Self.text(words) }

    static func text(_ words: [Lyrics.Word]) -> Text {
        var parts = LocalizedStringKey.StringInterpolation(literalCapacity: 0, interpolationCount: words.count * 2)
        for (index, word) in words.enumerated() {
            parts.appendInterpolation(Text(verbatim: word.text).customAttribute(WordMark(index: index, isWhole: word.hasJoinedLetters)))
            if !word.isLast { parts.appendInterpolation(Text(verbatim: " ")) }
        }
        return Text(LocalizedStringKey(stringInterpolation: parts))
    }
}

extension Lyrics.Word {
    /// Scripts whose letters join would break apart if each moved alone.
    var hasJoinedLetters: Bool { text.unicodeScalars.contains { (0x0590..<0x1100).contains($0.value) || (0x1780..<0x1880).contains($0.value) } }
}

private struct WordMark: TextAttribute {
    let index: Int
    let isWhole: Bool
}

/// When each letter of a word begins, and how long it takes. The letters of a
/// quick word follow each other in a fixed time. A held word is one slow wave
/// through its letters, so there is never a stop between two of them.
struct LetterTiming {
    /// How many letters move at the same time in a held word.
    private static let reach = 2.6
    static let quickest = 0.13

    let start: TimeInterval
    let step: TimeInterval
    let response: TimeInterval

    init(_ word: Lyrics.Word, count: Int) {
        let length = max(word.end - word.time, 0.1), count = Double(max(count, 1))
        let held = length / (count - 1 + Self.reach), slow = held * Self.reach / 4
        start = word.time
        if slow > Self.quickest {
            step = held
            response = min(slow, 0.42)
        } else {
            step = length / count
            response = Self.quickest
        }
    }

    func start(of index: Double) -> TimeInterval { start + step * index }
}

struct SungRenderer: TextRenderer {
    let words: [Lyrics.Word]
    let position: TimeInterval
    let fontSize: CGFloat
    let isStill: Bool

    var displayPadding: EdgeInsets { EdgeInsets(top: fontSize * 0.5, leading: fontSize * 0.5, bottom: fontSize * 0.5, trailing: fontSize * 0.5) }

    private struct Letter {
        let slice: Text.Layout.RunSlice
        let rect: CGRect
        let float: Double
        let glow: Double
        /// Of its left and right edge.
        let light: (Double, Double)

        func place(in context: GraphicsContext, _ fontSize: CGFloat) -> GraphicsContext {
            var context = context
            context.translateBy(x: 0, y: fontSize * (0.045 - float * 0.09))
            return context
        }
    }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        var counts: [Int: Int] = [:], seen: [Int: Int] = [:]
        for line in layout { for run in line { if let mark = run[WordMark.self] { counts[mark.index, default: 0] += run.count } } }
        for line in layout {
            var letters: [Letter] = []
            for run in line {
                guard let mark = run[WordMark.self], words.indices.contains(mark.index) else { continue }
                let word = words[mark.index], count = Double(counts[mark.index] ?? 1), isBackward = run.layoutDirection == .rightToLeft
                let length = max(word.end - word.time, 0.1), timing = LetterTiming(word, count: counts[mark.index] ?? 1)
                for slice in run {
                    let index = Double(seen[mark.index, default: 0])
                    seen[mark.index, default: 0] += 1
                    let order = isBackward ? count - 1 - index : index
                    let start = timing.start(of: order), slowness = timing.response / LetterTiming.quickest
                    let edges = (light(from: start, slowness), light(from: timing.start(of: order + 1), slowness))
                    letters.append(Letter(
                        slice: slice, rect: slice.typographicBounds.rect,
                        float: isStill ? 0.5 : Glide.value(position - (mark.isWhole ? word.time : start) + 0.1, response: mark.isWhole ? LetterTiming.quickest : timing.response),
                        glow: isStill ? 0 : min(max((length - 0.8) / 0.8, 0), 1) * Glide.bump(position - start + 0.1, peak: max(0.4, timing.step * 1.3)),
                        light: isBackward ? (edges.1, edges.0) : edges
                    ))
                }
            }
            draw(letters, in: context)
        }
    }

    private func light(from time: TimeInterval, _ slowness: Double) -> Double { Glide.value(position - time + 0.08, response: 0.075 * slowness) }

    private func draw(_ letters: [Letter], in context: GraphicsContext) {
        var waiting = context
        waiting.opacity = SungLine.dimmed
        var edge: [Letter] = []
        for letter in letters {
            if letter.glow > 0.01 {
                var glow = letter.place(in: context, fontSize)
                let strength = letter.glow * (letter.light.0 + letter.light.1) / 2
                glow.addFilter(.shadow(color: .white.opacity(strength * 0.5), radius: fontSize * 0.24, options: .shadowOnly))
                glow.draw(letter.slice, options: .disablesSubpixelQuantization)
            }
            if min(letter.light.0, letter.light.1) > 0.995 {
                letter.place(in: context, fontSize).draw(letter.slice, options: .disablesSubpixelQuantization)
            } else {
                letter.place(in: waiting, fontSize).draw(letter.slice, options: .disablesSubpixelQuantization)
                if max(letter.light.0, letter.light.1) > 0.005 { edge.append(letter) }
            }
        }
        // One edge of light for the whole row, running through its letters.
        edge.sort { $0.rect.minX < $1.rect.minX }
        guard let left = edge.first?.rect.minX, let right = edge.map(\.rect.maxX).max(), right > left else { return }
        var stops: [Gradient.Stop] = []
        for letter in edge {
            stops.append(.init(color: .white.opacity(letter.light.0), location: (letter.rect.minX - left) / (right - left)))
        }
        stops.append(.init(color: .white.opacity(edge.last?.light.1 ?? 0), location: 1))
        let area = edge.reduce(edge[0].rect) { $0.union($1.rect) }.insetBy(dx: -fontSize * 0.1, dy: -fontSize * 0.3)
        var lit = context
        lit.clipToLayer { layer in
            layer.fill(Path(area), with: .linearGradient(Gradient(stops: stops), startPoint: CGPoint(x: left, y: 0), endPoint: CGPoint(x: right, y: 0)))
        }
        for letter in edge { letter.place(in: lit, fontSize).draw(letter.slice, options: .disablesSubpixelQuantization) }
    }
}

/// A line without words: dots that grow into the wave of the music while it
/// plays on, fill with light, and are dots again when the voice comes back.
/// The same on both sides, with the low notes in the middle. Made up if
/// Mantle may not hear the player.
struct RestLine: View {
    let lock: LockScreen
    let start: TimeInterval
    let end: TimeInterval
    let state: MediaState
    let fontSize: CGFloat
    let place: SungLine.Place
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    static let count = 7
    static let middle = 3

    var body: some View {
        TimelineView(.animation(paused: place != .now || !state.isPlaying)) { context in
            let position = place == .next ? start : place == .past ? end : state.position(at: context.date)
            let progress = min(max((position - start) / max(end - start - 0.4, 1), 0), 1)
            let time = position - start, isMoving = place == .now && !reduceMotion
            let levels = isMoving ? (0...Self.middle).map { lock.sound.levels(delay: lock.delay, earlier: Double($0) * 0.04) } : []
            // Drawn, as the layout would round every height to whole pixels.
            Canvas { canvas, area in
                let width = fontSize * 0.2, gap = fontSize * 0.15
                for index in 0..<Self.count {
                    let step = abs(index - Self.middle)
                    let light = Glide.eased((progress * Double(Self.middle + 2) - Double(step)) / 2)
                    let height = isMoving ? Self.height(step, at: time, of: end - start, now: levels[0], earlier: levels[step]) : 0
                    let tall = width + (fontSize * 1.05 - width) * height
                    let bar = CGRect(x: Double(index) * (width + gap), y: (area.height - tall) / 2, width: width, height: tall)
                    canvas.fill(Path(roundedRect: bar, cornerRadius: width / 2), with: .color(.white.opacity(SungLine.dimmed + (1 - SungLine.dimmed) * light)))
                }
            }
            .frame(width: fontSize * (0.2 * Double(Self.count) + 0.15 * Double(Self.count - 1)))
        }
        // As tall as any other line.
        .frame(height: fontSize * 1.2)
        .accessibilityHidden(true)
    }

    /// From 0, a dot, to 1. `step` counts from the middle, and `earlier` is
    /// the sound a moment ago, so a beat runs outward.
    static func height(_ step: Int, at time: TimeInterval, of length: TimeInterval, now: SIMD4<Float>?, earlier: SIMD4<Float>?) -> Double {
        let grown = Glide.eased(time / 0.8) * Glide.eased((length - time - 0.1) / 0.9)
        let place = Double(step), shape = 1 - place * 0.14
        if let now, let earlier {
            // Its own notes and the beat together, without a corner where one overtakes the other.
            let own = Double(now[step]) * 0.7, beat = Double(earlier[0]) * 0.85
            return grown * shape * min((own * own + beat * beat).squareRoot(), 1)
        }
        let wave = 0.5 + 0.3 * sin(time * 3.4 - place * 0.8) + 0.18 * sin(time * 5.3 - place * 1.3)
        return grown * shape * min(max(wave, 0.04), 1)
    }
}
