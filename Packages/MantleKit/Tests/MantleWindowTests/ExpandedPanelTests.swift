import AppKit
import MantleCore
import MantleSDK
import SwiftUI
import Testing
@testable import ActivityFeature
@testable import CalendarFeature
@testable import ClipboardFeature
@testable import MantleWindow
@testable import MediaFeature
@testable import ShelfFeature
@testable import StatusFeature
@testable import TimerFeature

@MainActor
struct ExpandedPanelTests {
    /// Uses a real window, because system controls need one to draw.
    @Test func everyPanelFitsTheCanvas() async throws {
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

        let timer = TimerModule()
        let calendar = CalendarModule()
        calendar.access = .granted
        calendar.show(Agenda(events: [
            CalendarEvent(id: "1", title: "Design Review", start: .now + 600, end: .now + 2400, link: URL(string: "https://meet.google.com/a")),
            CalendarEvent(id: "2", title: "Lunch With the Team", start: .now + 7200, end: .now + 10800, color: .init(red: 0.2, green: 0.6, blue: 1)),
            CalendarEvent(id: "3", title: "Planning", start: .now + 14400, end: .now + 18000, color: .init(red: 0.3, green: 0.8, blue: 0.4)),
        ]))
        let activities = ActivityModule(defaults: defaults)
        activities.publish(Activity(id: "a", title: "Building Project", subtitle: "Compiling 42 of 100 files", symbolName: "hammer.fill", progress: .determinate(0.42)), source: "test")

        let registry = ModuleRegistry(
            modules: [media, timer, calendar, activities, ShelfModule(defaults: defaults), clipboard, status],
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
        let panel = NotchPanel(contentRect: NSRect(x: 0, y: 0, width: 480, height: 270))
        // Behind the wallpaper: drawn by the window server, invisible to people.
        panel.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopWindow)) - 1)
        let backdrop = Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
            let colors: [Color] = [.blue, .purple, .orange, .white, .cyan, .red]
            for index in 0..<24 {
                var line = Path()
                line.move(to: CGPoint(x: CGFloat(index) * 36, y: 0))
                line.addLine(to: CGPoint(x: CGFloat(index) * 36 - 240, y: size.height))
                context.stroke(line, with: .color(colors[index % colors.count]), lineWidth: 12)
            }
        }
        let host = NSHostingView(rootView: NotchSurface(model: model) { EmptyView() } expanded: {
            ExpandedPanelView(registry: registry)
        } tabBar: {
            ModuleTabBar(registry: registry)
        }.background(backdrop))
        panel.contentView = host
        panel.orderFrontRegardless()
        defer { panel.close() }

        for module in registry.modules {
            registry.select(module.id)
            model.adopt(module)
            try await Task.sleep(for: .milliseconds(500))
            #expect(registry.selectedModule?.id == module.id)
            #expect(model.hoverSize.height <= NotchScreenCoordinator.canvasSize.height)
            try capture(panel, named: "panel-\(module.id)")
        }

        timer.begin(minutes: 5)
        registry.select(timer.id)
        try await Task.sleep(for: .milliseconds(500))
        try capture(panel, named: "panel-timer-running")

        // Glass needs something behind it, so this one sits above the wallpaper.
        settings.progressiveBlur = true
        registry.select(media.id)
        model.adopt(media)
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
}
