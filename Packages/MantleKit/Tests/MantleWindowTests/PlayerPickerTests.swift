import AppKit
import MantleCore
import SwiftUI
import Testing
@testable import MantleWindow
@testable import MediaFeature

@MainActor
struct PlayerPickerTests {
    private func message(_ id: String, _ title: String, _ bundle: String, _ colors: [NSColor], current: Bool = false) -> MediaMessage {
        let cover = NSImage(size: NSSize(width: 200, height: 200), flipped: false) { rect in
            NSGradient(colors: colors)?.draw(in: rect, angle: 45)
            return true
        }
        return MediaMessage(
            id: id, bundle: bundle, isCurrent: current, title: title, artist: "Artist", isPlaying: true,
            duration: 240, elapsed: 60, pid: 1, artwork: cover.tiffRepresentation
        )
    }

    @Test func showsACircleForEachPlayer() async throws {
        let wallpaper = Image(nsImage: NSImage(contentsOfFile: "/System/Library/CoreServices/DefaultDesktop.heic") ?? NSImage())
            .resizable().scaledToFill().frame(width: 560, height: 270).clipped()
        let stage = try NotchStage(background: wallpaper)
        defer { stage.panel.close() }
        let model = stage.model
        let media = try #require(stage.registry.modules.first as? MediaModule)
        let players = [
            message("a", "Midnight Drive", "com.apple.Music", [.systemPink, .systemOrange], current: true),
            message("b", "A video in a browser tab", "com.apple.Safari", [.systemTeal, .systemBlue]),
            message("c", "Episode 12", "com.apple.podcasts", [.systemPurple, .systemIndigo]),
        ]
        stage.registry.select(media.id)
        for count in [1, 2, 3] {
            media.receive(MediaUpdate(players: Array(players.prefix(count))))
            model.hasSideControls = media.hasSideControls
            #expect(model.hasSideControls == (count > 1))
            model.open()
            try await Task.sleep(for: .milliseconds(900))
            try capture(stage.panel, named: "players-\(count)")
            #expect(model.hoverLeading == (count > 1 ? NotchModel.sideControlsWidth : 0))
        }
        #expect(model.bodySize.width / 2 + NotchModel.sideControlsWidth <= NotchScreenCoordinator.canvasSize.width / 2)
        media.choose("b")
        try await Task.sleep(for: .milliseconds(600))
        try capture(stage.panel, named: "players-other")
        var bare = players[1]
        bare.title = "Without a cover"
        bare.artwork = nil
        media.receive(MediaUpdate(players: [players[0], bare]))
        try await Task.sleep(for: .milliseconds(600))
        try capture(stage.panel, named: "players-bare")
        model.close()
        try await Task.sleep(for: .milliseconds(900))
        try capture(stage.panel, named: "players-bare-closed")
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["MANTLE_PERFORMANCE"] != nil))
    func switchesPlayersWithoutDroppingFrames() async throws {
        let stage = try NotchStage()
        defer { stage.panel.close() }
        let model = stage.model
        let media = try #require(stage.registry.modules.first as? MediaModule)
        stage.registry.select(media.id)
        media.receive(MediaUpdate(players: [
            message("a", "Midnight Drive", "com.apple.Music", [.systemPink, .systemOrange], current: true),
            message("b", "A video in a browser tab", "com.apple.Safari", [.systemTeal, .systemBlue]),
            message("c", "Episode 12", "com.apple.podcasts", [.systemPurple, .systemIndigo]),
        ]))
        model.hasSideControls = media.hasSideControls
        try await Task.sleep(for: .seconds(1))
        for round in 1...3 {
            for (name, change) in [
                ("open", { model.open() }), ("background", { media.choose("b") }), ("music", { media.choose("a") }), ("close", { model.close() }),
            ] as [(String, () -> Void)] {
                let recorder = try #require(FrameRecorder(screen: .main))
                change()
                try await Task.sleep(for: .milliseconds(800))
                let result = recorder.stop()
                print("PERF players \(round) \(name): dropped \(result.dropped) of \(result.frames), longest \((result.longest * 1000).rounded()) ms")
                #expect(result.dropped == 0)
            }
        }
    }
}
