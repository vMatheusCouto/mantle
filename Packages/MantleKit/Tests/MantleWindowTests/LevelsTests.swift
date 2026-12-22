import AppKit
import MantleCore
import SwiftUI
import Testing
@testable import MantleWindow
@testable import StatusFeature

@MainActor
struct LevelsTests {
    @Test func isOffUntilTurnedOn() throws {
        let defaults = try #require(UserDefaults(suiteName: "mantle.tests.\(UUID().uuidString)"))
        let settings = MantleSettings(defaults: defaults)
        let levels = LevelsModule(settings: settings)
        let registry = ModuleRegistry(modules: [levels], settings: settings)
        #expect(registry.enabledModules.isEmpty)
        registry.setEnabled(true, id: levels.id)
        #expect(registry.enabledModules.count == 1)
        #expect(MantleSettings(defaults: defaults).optedInModuleIDs == [levels.id])
        registry.setEnabled(false, id: levels.id)
        #expect(registry.enabledModules.isEmpty)
    }

    @Test func showsOverOtherActivities() async throws {
        let defaults = try #require(UserDefaults(suiteName: "mantle.tests.\(UUID().uuidString)"))
        let levels = LevelsModule(settings: MantleSettings(defaults: defaults))
        let stage = try NotchStage(background: LinearGradient(colors: [.indigo, .orange], startPoint: .leading, endPoint: .trailing), adding: [levels])
        defer { stage.panel.close() }
        stage.registry.setEnabled(true, id: levels.id)
        for (name, level) in [
            ("volume", Level(kind: .volume, value: 0.6)), ("volume-low", Level(kind: .volume, value: 0.0625)),
            ("muted", Level(kind: .volume, value: 0.6, isMuted: true)), ("brightness", Level(kind: .brightness, value: 0.8)),
        ] {
            levels.show(level)
            #expect(stage.registry.activeModule?.id == levels.id)
            try await Task.sleep(for: .milliseconds(700))
            try capture(stage.panel, named: "levels-\(name)")
        }
        try await Task.sleep(for: LevelsModule.displayTime)
        #expect(stage.registry.activeModule?.id != levels.id)
    }
}
