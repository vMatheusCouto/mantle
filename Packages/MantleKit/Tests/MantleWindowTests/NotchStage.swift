import AppKit
import MantleCore
import SwiftUI
import Testing
@testable import MantleWindow
@testable import MediaFeature
@testable import TimerFeature

/// A working notch with music playing, drawn behind the wallpaper.
@MainActor
struct NotchStage {
    let panel: NotchPanel
    let model: NotchModel
    let registry: ModuleRegistry

    init(background: some View = Color.clear, adding modules: [any NotchModule] = []) throws {
        let defaults = try #require(UserDefaults(suiteName: "mantle.tests.\(UUID().uuidString)"))
        let settings = MantleSettings(defaults: defaults)
        settings.progressiveBlur = true
        let artwork = NSImage(size: NSSize(width: 160, height: 160), flipped: false) { rect in
            NSGradient(starting: .systemTeal, ending: .systemIndigo)?.draw(in: rect, angle: 45)
            return true
        }
        let media = MediaModule(helper: .init(script: URL(filePath: "/"), library: URL(filePath: "/")))
        media.receive(MediaUpdate(players: [MediaMessage(
            title: "Song",
            artist: "Artist",
            isPlaying: true,
            duration: 600,
            elapsed: 10,
            artwork: artwork.tiffRepresentation
        )]))
        let registry = ModuleRegistry(modules: [media, TimerModule()] + modules, settings: settings)
        let model = NotchModel(
            geometry: NotchGeometry(
                screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 982),
                safeAreaTop: 38,
                auxiliaryLeftWidth: 662,
                auxiliaryRightWidth: 662,
                menuBarHeight: 38
            ),
            settings: settings
        )
        model.setHasActivity(true)
        model.adopt(media)
        panel = NotchPanel(contentRect: NSRect(origin: .zero, size: NotchScreenCoordinator.canvasSize))
        panel.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopWindow)) - 1)
        let content = NSHostingView(rootView: NotchSurface(model: model) {
            CompactActivityView(registry: registry, model: model)
        } alert: {
            AlertView(registry: registry)
        } expanded: {
            ExpandedPanelView(registry: registry)
        } tabBar: {
            ModuleTabBar(registry: registry, drop: model.drop)
        } sideControls: {
            ModuleSideControls(registry: registry)
        }.background(background))
        // As in the app: the window never sizes itself to its content.
        content.sizingOptions = []
        panel.contentView = content
        panel.orderFrontRegardless()
        self.model = model
        self.registry = registry
    }
}
