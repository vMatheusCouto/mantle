import AppKit
import MantleCore
import MantleSDK
import SwiftUI
import Testing
@testable import ActivityFeature
@testable import CalendarFeature
@testable import MantleWindow
@testable import MediaFeature
@testable import TimerFeature

@MainActor
struct CompactActivityTests {
    @Test func sidesFitTheirContent() async throws {
        let defaults = try #require(UserDefaults(suiteName: "mantle.tests.\(UUID().uuidString)"))
        let media = MediaModule(helper: .init(script: URL(filePath: "/"), library: URL(filePath: "/")))
        media.receive(MediaUpdate(players: [MediaMessage(title: "Song", isPlaying: true)]))
        let timer = TimerModule()
        timer.begin(minutes: 25)
        let calendar = CalendarModule()
        calendar.access = .granted
        calendar.show(Agenda(events: [CalendarEvent(id: "1", title: "Review", start: .now + 780, end: .now + 2400)]))
        let activities = ActivityModule(defaults: defaults)
        activities.publish(Activity(id: "a", title: "Build", symbolName: "hammer.fill", progress: .determinate(0.6)), source: "test")

        let modules: [any NotchModule] = [media, timer, calendar, activities]
        for module in modules {
            let settings = MantleSettings(defaults: defaults)
            settings.compactHiddenModuleIDs = []
            let registry = ModuleRegistry(modules: [module], settings: settings)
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
            let panel = NotchPanel(contentRect: NSRect(x: 0, y: 0, width: 480, height: 60))
            panel.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopWindow)) - 1)
            panel.contentView = NSHostingView(rootView: NotchSurface(model: model) {
                CompactActivityView(registry: registry, model: model)
            } expanded: {
                EmptyView()
            } tabBar: {
                EmptyView()
            }.background(.indigo))
            panel.orderFrontRegardless()
            defer { panel.close() }
            try await Task.sleep(for: .milliseconds(700))
            // Text needs more room than the smallest slot.
            if module.id == timer.id { #expect(model.compactSlotWidth > 50) }
            #expect(model.compactWidth <= NotchScreenCoordinator.canvasSize.width)
            try capture(panel, named: "compact-\(module.id)")
        }
    }
}
