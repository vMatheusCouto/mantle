// Composes the song of the setup, so its source is part of the project: a short
// swell, three layers of the same length that repeat without a seam, and a last
// chord.
// Usage: swiftc -O Scripts/compose-setup-music.swift -o /tmp/compose && /tmp/compose <directory>
import Foundation

let rate = 44_100.0
let beat = 60.0 / 80
let bar = 4 * beat
let length = 8 * bar
/// Rings out over the start of the next round.
let tail = 5.0
let count = Int((length + tail) * rate)

struct Track {
    var left = [Double](repeating: 0, count: count), right = [Double](repeating: 0, count: count)

    mutating func add(at start: Double, duration: Double, pan: Double = 0, _ voice: (Double) -> Double) {
        let first = max(Int(start * rate), 0), last = min(first + Int(duration * rate), count)
        guard first < last else { return }
        let l = cos((pan + 1) * .pi / 4), r = sin((pan + 1) * .pi / 4)
        for index in first..<last {
            let value = voice(Double(index - first) / rate)
            left[index] += value * l
            right[index] += value * r
        }
    }
}

func frequency(_ note: Int) -> Double { 440 * pow(2, Double(note - 69) / 12) }

/// Soft hammer on strings: high partials fade first and are slightly sharp.
func piano(_ note: Int, _ level: Double) -> (Double) -> Double {
    let base = frequency(note)
    let partials = (1...9).compactMap { n -> (Double, Double, Double)? in
        let f = base * Double(n) * sqrt(1 + 0.0004 * Double(n * n))
        guard f < 9_000 else { return nil }
        return (f, pow(Double(n), -1.9) * (n == 2 ? 1.2 : 1), 0.9 + Double(n) * 0.75 + base / 700)
    }
    return { t in
        var sum = 0.0
        for (f, amplitude, decay) in partials {
            sum += amplitude * exp(-t * decay) * (sin(2 * .pi * f * t) + sin(2 * .pi * f * 1.0008 * t)) / 2
        }
        return sum * level * min(t / 0.006, 1)
    }
}

/// Rounder and shorter, close to a mallet.
func pluck(_ note: Int, _ level: Double) -> (Double) -> Double {
    let f = frequency(note)
    return { t in
        let tone = sin(2 * .pi * f * t + 1.4 * exp(-t * 14) * sin(2 * .pi * f * 2 * t))
        return tone * exp(-t * 5.5) * level * min(t / 0.003, 1)
    }
}

func pad(_ note: Int, _ level: Double, _ duration: Double) -> (Double) -> Double {
    let f = frequency(note)
    return { t in
        let envelope = min(t / 1.1, 1) * min(max(duration - t, 0) / 1.4, 1)
        var sum = 0.0
        for n in 1...5 {
            let level = pow(Double(n), -2.1)
            for detune in [0.9975, 1, 1.0027] { sum += level * sin(2 * .pi * f * Double(n) * detune * t + Double(n) * detune * 9) }
        }
        return sum / 3 * envelope * envelope * level
    }
}

func bass(_ note: Int, _ level: Double, _ duration: Double) -> (Double) -> Double {
    let f = frequency(note)
    return { t in
        let envelope = min(t / 0.03, 1) * min(max(duration - t, 0) / 0.3, 1) * exp(-t * 0.35)
        return (sin(2 * .pi * f * t) + 0.25 * sin(4 * .pi * f * t)) * envelope * level
    }
}

func kick(_ level: Double) -> (Double) -> Double {
    { t in sin(2 * .pi * (48 * t + 3.2 * (1 - exp(-t * 28)))) * exp(-t * 11) * level * min(t / 0.002, 1) }
}

/// Eight delays feeding one another, darker with every pass.
func reverb(_ dry: Track, mix: Double) -> Track {
    let sizes = [1_557, 1_867, 2_203, 2_591, 2_999, 3_359, 3_797, 4_201]
    var lines = sizes.map { [Double](repeating: 0, count: $0) }
    var positions = [Int](repeating: 0, count: 8), damped = [Double](repeating: 0, count: 8)
    var wet = dry
    for index in 0..<count {
        var out = [Double](repeating: 0, count: 8)
        for line in 0..<8 {
            damped[line] += 0.38 * (lines[line][positions[line]] - damped[line])
            out[line] = damped[line] * 0.86
        }
        let shared = out.reduce(0, +) / 4
        for line in 0..<8 {
            lines[line][positions[line]] = (line % 2 == 0 ? dry.left[index] : dry.right[index]) * 0.35 + out[line] - shared
            positions[line] = (positions[line] + 1) % sizes[line]
        }
        wet.left[index] = dry.left[index] + (out[0] + out[2] + out[4] + out[6]) * mix
        wet.right[index] = dry.right[index] + (out[1] + out[3] + out[5] + out[7]) * mix
    }
    return wet
}

// B minor, G, D over F sharp, A, then the same with E minor in place of G.
let chords = [
    [47, 57, 62, 66, 73], [43, 57, 59, 62, 66], [42, 57, 62, 64, 69], [45, 57, 59, 64, 71],
    [47, 57, 62, 66, 69], [40, 55, 59, 62, 66], [43, 57, 59, 62, 69], [45, 57, 59, 62, 64],
]

/// Pads and a slow piano. Always there.
func air() -> Track {
    var track = Track()
    let melody: [[(Double, Int, Double)]] = [
        [(0, 78, 1), (2.5, 76, 0.6), (3, 73, 0.75)], [(0, 74, 0.95), (3, 73, 0.6)],
        [(0, 69, 0.9), (1.5, 74, 0.7), (2, 76, 0.85)], [(0, 73, 0.9), (2, 71, 0.65)],
        [(0, 78, 1), (1.5, 81, 0.75), (2, 78, 0.7)], [(0, 79, 0.9), (2.5, 78, 0.6), (3, 74, 0.7)],
        [(0, 76, 0.9), (2, 74, 0.7)], [(0, 73, 0.8), (2, 71, 0.6), (3, 69, 0.55)],
    ]
    for (index, chord) in chords.enumerated() {
        let start = Double(index) * bar
        for (voice, note) in chord.dropFirst().enumerated() {
            track.add(at: start, duration: bar + 1.4, pan: Double(voice) * 0.4 - 0.6, pad(note, 0.055, bar + 1.4))
        }
        track.add(at: start, duration: bar + 1.4, pad(chord[0], 0.05, bar + 1.4))
        for (step, voice) in [0, 2, 3, 4].enumerated() {
            // Rolled by hand.
            track.add(at: start + Double(step) * 0.028, duration: 4.5, pan: Double(voice) * 0.2 - 0.4, piano(chord[voice], 0.1))
        }
        for (at, note, level) in melody[index] {
            track.add(at: start + at * beat + 0.007, duration: 4, pan: 0.12, piano(note, 0.21 * level))
        }
    }
    return reverb(track, mix: 0.6)
}

/// Mallets and bass.
func motion() -> Track {
    var track = Track()
    let pattern = [4, 2, 3, 1, 4, 3, 2, 3, 4, 2, 3, 1, 3, 4, 2, 3]
    for (index, chord) in chords.enumerated() {
        let start = Double(index) * bar
        for (at, long) in [(0.0, 1.4), (1.5, 0.9), (2.5, 1.4)] {
            track.add(at: start + at * beat, duration: long * beat, bass(chord[0] - 12, 0.3, long * beat))
        }
        for (step, voice) in pattern.enumerated() {
            let level = step % 4 == 0 ? 0.13 : step % 2 == 0 ? 0.09 : 0.06
            for echo in 0..<3 {
                track.add(
                    at: start + Double(step) * beat / 4 + Double(echo) * beat * 0.75, duration: 1.1, pan: echo % 2 == 0 ? 0.35 : -0.45,
                    pluck(chord[voice] + 12, level * pow(0.34, Double(echo)))
                )
            }
        }
    }
    return reverb(track, mix: 0.4)
}

/// A soft kick on every beat, with brushes between them.
func pulse() -> Track {
    var track = Track(), random = SystemRandomNumberGenerator()
    for hit in 0..<32 {
        let start = Double(hit) * beat
        track.add(at: start, duration: 0.5, kick(hit % 4 == 0 ? 0.4 : 0.32))
        for (at, level) in [(0.5, 0.05), (0.75, 0.018)] {
            var last = 0.0
            track.add(at: start + at * beat, duration: 0.16, pan: 0.25) { t in
                let noise = Double.random(in: -1...1, using: &random)
                defer { last = noise }
                return (noise - last) * level * exp(-t * 34) * min(t / 0.004, 1)
            }
        }
    }
    return reverb(track, mix: 0.12)
}

/// Two beats that lead into the first chord.
func swell() -> Track {
    var track = Track()
    for (voice, note) in [54, 62, 66, 69, 78].enumerated() {
        let f = frequency(note)
        track.add(at: 0, duration: 2 * beat, pan: Double(voice) * 0.3 - 0.6) { t in
            pow(t / (2 * beat), 2.6) * 0.09 * (sin(2 * .pi * f * t) + 0.3 * sin(4 * .pi * f * 1.001 * t))
        }
    }
    return reverb(track, mix: 0.5)
}

/// Comes to rest on D, and rings out.
func ending() -> Track {
    var track = Track()
    for (step, note) in [38, 50, 57, 62, 66, 69, 76].enumerated() {
        track.add(at: Double(step) * 0.055, duration: 8, pan: Double(step) * 0.2 - 0.6, piano(note, step == 6 ? 0.2 : 0.15))
    }
    track.add(at: 1.5, duration: 7, pan: 0.2, piano(81, 0.1))
    for (voice, note) in [50, 57, 62, 66].enumerated() {
        let f = frequency(note)
        track.add(at: 0, duration: 8, pan: Double(voice) * 0.4 - 0.6) { t in
            min(t / 0.25, 1) * pow(max(1 - t / 8, 0), 2.2) * 0.05 * (sin(2 * .pi * f * t) + 0.25 * sin(4 * .pi * f * 1.001 * t))
        }
    }
    return reverb(track, mix: 0.75)
}

/// - Parameter gain: The same for all layers, so they keep their balance.
func write(_ track: Track, seconds: Double, gain: Double, repeats: Bool, to directory: URL, name: String) throws {
    let frames = Int(seconds * rate)
    var samples = Data(capacity: frames * 4)
    for index in 0..<frames {
        // What rings past the end belongs over the start.
        let wrapped = index + frames
        let left = track.left[index] + (repeats && wrapped < count ? track.left[wrapped] : 0)
        let right = track.right[index] + (repeats && wrapped < count ? track.right[wrapped] : 0)
        for value in [left, right] {
            withUnsafeBytes(of: Int16(tanh(value * gain) * 32_000).littleEndian) { samples.append(contentsOf: $0) }
        }
    }
    var file = Data()
    func append(_ text: String) { file.append(contentsOf: text.utf8) }
    func append<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { file.append(contentsOf: $0) } }
    append("RIFF"); append(UInt32(36 + samples.count)); append("WAVEfmt ")
    append(UInt32(16)); append(UInt16(1)); append(UInt16(2)); append(UInt32(rate)); append(UInt32(rate * 4)); append(UInt16(4)); append(UInt16(16))
    append("data"); append(UInt32(samples.count)); file.append(samples)
    let wave = directory.appending(path: "\(name).wav")
    try file.write(to: wave)
    let encoder = try Process.run(URL(filePath: "/usr/bin/afconvert"), arguments: [
        "-f", "m4af", "-d", "aac", "-b", "128000", wave.path, directory.appending(path: "\(name).m4a").path,
    ])
    encoder.waitUntilExit()
}

let directory = URL(filePath: CommandLine.arguments[1])
for (name, track, gain) in [("air", air(), 1.5), ("motion", motion(), 0.6), ("pulse", pulse(), 0.9)] {
    try write(track, seconds: length, gain: gain, repeats: true, to: directory, name: name)
}
try write(swell(), seconds: 2 * beat, gain: 0.85, repeats: false, to: directory, name: "swell")
try write(ending(), seconds: 9, gain: 0.85, repeats: false, to: directory, name: "ending")
