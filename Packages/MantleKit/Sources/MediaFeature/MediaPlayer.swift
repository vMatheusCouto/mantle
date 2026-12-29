import AppKit
import SwiftUI

/// An app that plays media, and what it plays.
struct MediaPlayer: Identifiable {
    let id: String
    let bundle: String?
    let name: String?
    let icon: NSImage?
    /// What the notch shows. Ahead of `reported` while a jump is under way.
    var state: MediaState
    var reported: MediaState
    var isSeeking = false
    /// What a click on play or pause asked for, until the player had time to follow.
    var awaited: Bool?
    /// The position in the last report while it played.
    var playedFrom: TimeInterval?
    /// The last click or jump. Whatever was measured before knows nothing about it.
    var touchedAt: Date?
    /// Where to jump once a finished player plays again.
    var resumesAt: TimeInterval?
    /// The one that media keys and system controls reach.
    var isCurrent: Bool
    var artwork: CGImage?
    /// Taken from the artwork, for the playing indicator.
    var tint: Color = .primary
    /// Nil if it was already paused when first seen.
    var pausedAt: Date?
    /// Paused, but not for longer than the user wants to see it.
    var isRecent = false

    init(_ state: MediaState, id: String, bundle: String?, isCurrent: Bool) {
        self.id = id
        self.bundle = bundle
        self.state = state
        reported = state
        self.isCurrent = isCurrent
        let app = bundle.flatMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
        name = app.map { FileManager.default.displayName(atPath: $0.path).replacing(/\.app$/, with: "") }
        icon = app.map { NSWorkspace.shared.icon(forFile: $0.path) }
    }

    /// Whether it still deserves a place in the notch.
    var isLive: Bool { state.isPlaying || isRecent }
}
