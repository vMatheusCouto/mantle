import AppKit
import SwiftUI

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
    var playedFrom: TimeInterval?
    /// The last click or jump. Whatever was measured before knows nothing about it.
    var touchedAt: Date?
    var resumesAt: TimeInterval?
    /// The one that media keys and system controls reach.
    var isCurrent: Bool
    var artwork: CGImage?
    var tint: Color = .primary
    /// Nil if it was already paused when first seen.
    var pausedAt: Date?
    /// No longer reported by its app, which some do soon after a pause.
    var isGone = false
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

    var isLive: Bool { state.isPlaying || isRecent }
}
