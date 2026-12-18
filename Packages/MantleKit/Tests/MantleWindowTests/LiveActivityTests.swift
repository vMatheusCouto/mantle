import AppKit
import MantleCore
import SwiftUI
import Testing
@testable import LiveFeature
@testable import MantleWindow

@MainActor
struct LiveActivityTests {
    @Test func callsShowAnEventThenTheirDuration() async throws {
        let defaults = try #require(UserDefaults(suiteName: "mantle.tests.\(UUID().uuidString)"))
        let settings = MantleSettings(defaults: defaults)
        let calls = CallModule(), recording = RecordingModule()
        let registry = ModuleRegistry(modules: [calls, recording], settings: settings)
        #expect(registry.panelModules.isEmpty && registry.selectedModule == nil)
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
        let panel = NotchPanel(contentRect: NSRect(origin: .zero, size: NotchScreenCoordinator.canvasSize))
        panel.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopWindow)) - 1)
        panel.contentView = NSHostingView(rootView: NotchSurface(model: model) {
            CompactActivityView(registry: registry, model: model)
        } alert: {
            AlertView(registry: registry)
        } expanded: { EmptyView() } tabBar: { EmptyView() }.background(.gray))
        panel.orderFrontRegardless()
        defer { panel.close() }

        calls.show(Call(app: try #require(CallApp(process: "com.apple.avconferenced")), start: .now - 252))
        model.setHasActivity(true)
        model.setHasAlert(registry.alertingModule != nil)
        #expect(model.presentation == .peek)
        try await Task.sleep(for: .milliseconds(900))
        try capture(panel, named: "live-call-event")
        model.setHasAlert(false)
        try await Task.sleep(for: .milliseconds(900))
        try capture(panel, named: "live-call")
        calls.show(nil)
        recording.update(isRecording: true, at: .now - 75)
        #expect(registry.activeModule?.id == recording.id)
        try await Task.sleep(for: .milliseconds(900))
        try capture(panel, named: "live-recording")
    }
}
