import Foundation

/// A volume or brightness to show, from 0 to 1.
struct Level: Sendable, Equatable {
    enum Kind: Sendable { case volume, brightness }

    let kind: Kind
    var value: Double
    var isMuted = false

    /// What the bar fills to. Muted sound keeps its level, but nothing is heard.
    var shown: Double { isMuted ? 0 : value }

    /// The level one key press away, on the same steps the system uses.
    static func step(from value: Double, up: Bool, isFine: Bool) -> Double {
        let steps: Double = isFine ? 64 : 16
        // Levels read back from hardware are slightly off the step.
        let position = value * steps, tolerance = 0.05
        let next = up ? (position + tolerance).rounded(.down) + 1 : (position - tolerance).rounded(.up) - 1
        return min(max(next / steps, 0), 1)
    }
}

/// A key press that changes a level.
struct LevelKey: Sendable, Equatable {
    enum Action: Sendable { case volumeUp, volumeDown, mute, brightnessUp, brightnessDown }

    let action: Action
    let isDown: Bool
    let isRepeat: Bool

    /// - Parameter data: `data1` of a system defined event for a special key.
    init?(data: Int) {
        switch data >> 16 {
        case 0: action = .volumeUp
        case 1: action = .volumeDown
        case 2: action = .brightnessUp
        case 3: action = .brightnessDown
        case 7: action = .mute
        default: return nil
        }
        isDown = (data & 0xFF00) >> 8 == 0x0A
        isRepeat = data & 1 == 1
    }
}
