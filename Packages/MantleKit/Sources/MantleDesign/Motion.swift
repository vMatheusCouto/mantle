import SwiftUI

/// Shared animation tokens. Every notch transition goes through these so the
/// whole app moves with one consistent physical feel.
public enum Motion {
    // Height settles slightly after width, so the body stretches like a liquid
    // instead of scaling like a picture.
    public static let expandWidth = Animation.spring(duration: 0.4, bounce: 0.06)
    public static let expandHeight = Animation.spring(duration: 0.46, bounce: 0.12)
    public static let collapse = Animation.spring(duration: 0.36, bounce: 0)
    public static let compact = Animation.spring(duration: 0.36, bounce: 0.1)
    /// A highlight gliding to the next choice.
    public static let selection = Animation.spring(duration: 0.32, bounce: 0.14)
    public static let content = Animation.smooth(duration: 0.3)
    public static let contentOut = Animation.smooth(duration: 0.2)
    public static let press = Animation.spring(duration: 0.25, bounce: 0.15)

    /// Falls back to a short fade when Reduce Motion is enabled.
    public static func resolved(_ animation: Animation, reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeOut(duration: 0.15) : animation
    }
}

extension AnyTransition {
    /// Content coming into focus as the notch opens, and leaving quickly.
    @MainActor public static func notchExpanded(reduceMotion: Bool) -> AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(
            insertion: AnyTransition(.blurReplace).animation(Motion.content),
            removal: AnyTransition(.blurReplace).animation(Motion.contentOut)
        )
    }

    /// Overlaps with the expanded content, so shared elements stay visible
    /// while they travel.
    @MainActor public static func notchCompact(reduceMotion: Bool) -> AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(
            insertion: AnyTransition.opacity.animation(.smooth(duration: 0.14)),
            removal: AnyTransition.opacity.animation(.smooth(duration: 0.3).delay(0.06))
        )
    }

    /// Swaps one module for another in place.
    @MainActor public static func notchSwap(reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .opacity : AnyTransition(.blurReplace)
    }
}

extension EnvironmentValues {
    /// Links elements that travel between the compact and expanded notch.
    @Entry public var notchNamespace: Namespace.ID?
}

extension View {
    /// Moves this element to its counterpart when the notch opens or closes.
    /// Apply before any fixed frame, so the size can follow too.
    public func notchShared(_ id: String, properties: MatchedGeometryProperties = .frame) -> some View {
        modifier(SharedElement(id: id, properties: properties))
    }
}

private struct SharedElement: ViewModifier {
    let id: String
    let properties: MatchedGeometryProperties
    @Environment(\.notchNamespace) private var namespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if let namespace, !reduceMotion {
            content.matchedGeometryEffect(id: id, in: namespace, properties: properties)
        } else {
            content
        }
    }
}

/// Dips slightly while held.
public struct PressButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(Motion.press, value: configuration.isPressed)
    }
}
