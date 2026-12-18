import AppKit
import MantleCore
import SwiftUI
import Testing
@testable import ClipboardFeature
@testable import MantleWindow
@testable import MediaFeature
@testable import ShelfFeature
@testable import StatusFeature
@testable import TimerFeature

@MainActor
struct ExpandedPanelTests {
    /// Uses a real window, because system controls need one to draw.
    @Test func everyPanelUsesSystemControls() async throws {
        let defaults = try #require(UserDefaults(suiteName: "mantle.tests.\(UUID().uuidString)"))
        let settings = MantleSettings(defaults: defaults)

        let media = MediaModule(helper: .init(script: URL(filePath: "/"), library: URL(filePath: "/")))
        let still = NSImage(size: NSSize(width: 160, height: 90), flipped: false) { rect in
            NSGradient(starting: .systemTeal, ending: .systemIndigo)?.draw(in: rect, angle: 45)
            return true
        }
        media.receive(MediaMessage(
            title: "A Fairly Long Video Title That Truncates",
            artist: "Artist",
            isPlaying: true,
            duration: 108,
            elapsed: 65,
            artwork: still.tiffRepresentation
        ))
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        let clipboard = ClipboardModule(pasteboard: pasteboard)
        for text in ["https://example.com", "let notch = Notch()", "Meeting moved to 3 PM"] {
            pasteboard.clearContents()
            pasteboard.setString(text, forType: .string)
            clipboard.captureIfChanged()
        }
        let status = StatusModule()
        status.start()
        defer { status.stop() }

        let registry = ModuleRegistry(
            modules: [media, TimerModule(), ShelfModule(defaults: defaults), clipboard, status],
            settings: settings
        )
        let geometry = NotchGeometry(
            screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 982),
            safeAreaTop: 38,
            auxiliaryLeftWidth: 662,
            auxiliaryRightWidth: 662,
            menuBarHeight: 38
        )
        let model = NotchModel(geometry: geometry, settings: settings)
        model.open()
        let panel = NotchPanel(contentRect: NSRect(x: 0, y: 0, width: 480, height: 240))
        // Behind the wallpaper: drawn by the window server, invisible to people.
        panel.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopWindow)) - 1)
        let host = NSHostingView(rootView: NotchSurface(model: model) { EmptyView() } expanded: {
            ExpandedPanelView(registry: registry, model: model)
        })
        panel.contentView = host
        panel.orderFrontRegardless()
        defer { panel.close() }

        for (index, module) in registry.modules.enumerated() {
            registry.select(module.id)
            model.moduleShowsTabs = module.showsTabs
            try await Task.sleep(for: .milliseconds(500))
            let views = Self.descendants(of: host)
            let tabs = views.compactMap { $0 as? NSSegmentedControl }.first
            if module.showsTabs {
                #expect(tabs?.segmentCount == registry.modules.count)
                #expect(tabs?.selectedSegment == index)
            } else {
                #expect(tabs == nil)
            }
            try capture(panel, named: "panel-\(module.id)")
        }

        // Glass needs something behind it, so this one sits above the wallpaper.
        settings.progressiveBlur = true
        registry.select(media.id)
        model.moduleShowsTabs = media.showsTabs
        model.toggleTabs()
        panel.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopWindow)) + 1)
        panel.orderFrontRegardless()
        try await Task.sleep(for: .milliseconds(700))
        try capture(panel, named: "panel-glass")
    }

    /// Saves what the window server shows, including Liquid Glass.
    private func capture(_ window: NSWindow, named name: String) throws {
        guard let directory = ProcessInfo.processInfo.environment["MANTLE_SNAPSHOT_DIR"] else { return }
        let path = URL(filePath: directory).appending(path: "\(name).png").path
        let process = try Process.run(
            URL(filePath: "/usr/sbin/screencapture"),
            arguments: ["-x", "-o", "-l", String(window.windowNumber), path]
        )
        process.waitUntilExit()
        #expect(process.terminationStatus == 0)
    }

    private static func descendants(of view: NSView) -> [NSView] {
        view.subviews + view.subviews.flatMap(descendants)
    }
}
