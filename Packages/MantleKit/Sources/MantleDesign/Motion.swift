import SwiftUI

/// Shared animation tokens. Every notch transition goes through these so the
/// whole app moves with one consistent physical feel.
public enum Motion {
    public static let expand = Animation.spring(response: 0.38, dampingFraction: 0.82)
    public static let collapse = Animation.spring(response: 0.34, dampingFraction: 0.95)
    public static let compact = Animation.spring(response: 0.32, dampingFraction: 0.86)
    public static let content = Animation.smooth(duration: 0.22)

    /// Falls back to a short fade when Reduce Motion is enabled.
    public static func resolved(_ animation: Animation, reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeOut(duration: 0.15) : animation
    }
}
