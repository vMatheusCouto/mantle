import AppKit
import MantleCore
import SwiftUI
import Testing
@testable import MantleWindow
@testable import StatusFeature

@MainActor
struct AccessoryAlertTests {
    @Test func connectedAccessoriesShowTheirModel() async throws {
        let accessories = [
            Accessory(kind: .headphones, name: "Headphones"),
            Accessory(kind: .headphones, name: "AirPods"),
            Accessory(kind: .headphones, name: "AirPods Pro"),
            Accessory(kind: .headphones, name: "AirPods Max"),
            Accessory(kind: .headphones, name: "Beats Studio"),
            Accessory(kind: .controller, name: "Wireless Controller", battery: 80),
        ]
        for accessory in accessories {
            let defaults = try #require(UserDefaults(suiteName: "mantle.tests.\(UUID().uuidString)"))
            let settings = MantleSettings(defaults: defaults)
            let status = StatusModule()
            let registry = ModuleRegistry(modules: [status], settings: settings)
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
                EmptyView()
            } alert: {
                AlertView(registry: registry)
            } expanded: {
                EmptyView()
            } tabBar: {
                EmptyView()
            }.background(.gray))
            panel.orderFrontRegardless()
            defer { panel.close() }

            #expect(NSImage(systemSymbolName: accessory.symbolName, accessibilityDescription: nil) != nil)
            #expect(registry.alertingModule == nil)
            status.announce(.connected(accessory))
            #expect(registry.alertingModule?.id == status.id)
            model.setHasAlert(true)
            for (index, pause) in [250, 250, 1100].enumerated() {
                try await Task.sleep(for: .milliseconds(pause))
                try capture(panel, named: "alert-\(accessory.symbolName)-\(index)")
            }
        }
    }
}
