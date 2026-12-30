import AppKit
@testable import MediaFeature
import SwiftUI
import Testing

@MainActor
struct LockScreenAccessibilityTests {
    @Test(arguments: [true, false]) func everyControlHasAName(isMini: Bool) async throws {
        let media = MediaModule.sample()
        media.demonstrate(title: "Blue Hour", artist: "Mantle", cover: nil, elapsed: 2, duration: 192)
        let lock = LockScreen.sample(media: media, lyrics: "[00:01.00] The light comes down slowly\n[00:06.00] and it stays")
        lock.isMini = isMini
        let window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 1470, height: 956), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopWindow)) - 1)
        let view = NSHostingView(rootView: LockPlayer(lock: lock).frame(width: 1470, height: 956))
        view.sizingOptions = []
        window.contentView = view
        window.orderFrontRegardless()
        defer { window.close() }
        try await expectSpokenNames(in: view, panel: isMini ? "lock-mini" : "lock", atLeast: 3)
    }
}
