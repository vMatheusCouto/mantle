import AppKit
import MantleCore
import SwiftUI
import Testing
@testable import MantleWindow
@testable import UpdateFeature

@MainActor
struct UpdateTests {
    @Test func theOfferIsAnsweredOnce() {
        let module = UpdateModule()
        var answers: [Bool] = []
        module.offer("2027.1.0") { answers.append($0) }
        #expect(module.alertID != nil && module.isBusy)
        module.reply(true)
        module.end()
        #expect(answers == [true])
        module.offer("2027.1.0") { answers.append($0) }
        module.end()
        #expect(answers == [true, false])
        #expect(module.alertID == nil && module.phase == nil)
    }

    @Test func theRingFillsBesideTheNotch() {
        let module = UpdateModule()
        module.load(0.4)
        #expect(module.compactPriority == .elevated && module.progress == 0.4)
        module.load(3)
        #expect(module.progress == 1)
        module.reportFailure()
        #expect(module.compactPriority == nil && module.alertID != nil && !module.isBusy)
    }

    @Test func itIsNotAChoiceInSettings() throws {
        let module = UpdateModule()
        let settings = MantleSettings(defaults: try #require(UserDefaults(suiteName: "mantle.tests.\(UUID().uuidString)")))
        let registry = ModuleRegistry(modules: [], essentials: [module], settings: settings)
        module.check()
        #expect(registry.alertingModule?.id == module.id)
        #expect(registry.modules.isEmpty && registry.panelModules.isEmpty)
    }

    @Test func eachStepShows() async throws {
        let module = UpdateModule()
        let stage = try NotchStage(background: LinearGradient(colors: [.indigo, .orange], startPoint: .leading, endPoint: .trailing), adding: [module])
        defer { stage.panel.close() }
        module.offer("2027.1.0") { _ in }
        stage.model.setHasAlert(true)
        #expect(stage.model.presentation == .peek)
        try await Task.sleep(for: .milliseconds(900))
        try capture(stage.panel, named: "update-1-offer")
        module.reply(true)
        module.load(0.6)
        try await Task.sleep(for: .milliseconds(700))
        try capture(stage.panel, named: "update-2-loading")
        let installing = Task { await module.install() }
        try await Task.sleep(for: .milliseconds(900))
        try capture(stage.panel, named: "update-3-installing")
        await installing.value
        let celebrating = Task { await module.celebrate("2027.1.0") }
        for moment in 1...4 {
            try await Task.sleep(for: .milliseconds(260))
            try capture(stage.panel, named: "update-4-updated-\(moment)")
        }
        try await Task.sleep(for: .milliseconds(900))
        try capture(stage.panel, named: "update-5-rest")
        await celebrating.value
        #expect(module.alertID == nil)
    }

    @Test func whatIsNewOpensInPlace() async throws {
        let module = UpdateModule()
        let stage = try NotchStage(background: LinearGradient(colors: [.indigo, .orange], startPoint: .leading, endPoint: .trailing), adding: [module])
        defer { stage.panel.close() }
        let points = [
            NewsPoint("A blurred cover behind your music", symbol: "music.note"),
            NewsPoint("Hovering opens what you see", symbol: "cursorarrow"),
            NewsPoint("This list, after every update", symbol: "sparkles"),
        ]
        let celebrating = Task { await module.celebrate("2027.1.0", news: points) }
        try await Task.sleep(for: .milliseconds(100))
        stage.model.setHasAlert(true)
        let height = stage.model.bodySize.height
        try await Task.sleep(for: .milliseconds(1500))
        try capture(stage.panel, named: "news-1-button")
        let root = try #require(stage.panel.contentView)
        func buttons() -> [String] { spokenElements(in: root).filter { $0.role == "AXButton" }.compactMap(\.name) }
        #expect(buttons() == ["What’s New"])
        module.read()
        stage.model.alertHeight = module.alertHeight
        #expect(stage.model.bodySize.height > height + 60)
        #expect(stage.model.bodySize.height < NotchScreenCoordinator.canvasSize.height)
        try await Task.sleep(for: .milliseconds(160))
        try capture(stage.panel, named: "news-2-opening")
        try await Task.sleep(for: .milliseconds(900))
        try capture(stage.panel, named: "news-3-list")
        #expect(buttons() == ["Close"])
        let spoken = spokenElements(in: root)
        for text in ["A blurred cover behind your music", "Hovering opens what you see"] {
            #expect(spoken.contains { $0.name == text || $0.element.value(forKey: "accessibilityValue") as? String == text })
        }
        // Close ends it at once.
        module.end()
        await celebrating.value
        #expect(module.alertID == nil && !module.isReading && module.alertHeight == NotchModel.alertHeight)
    }

    @Test func theNewsDoesNotInterruptAnUpdate() async {
        let module = UpdateModule()
        module.load(0.4)
        await module.showNews([NewsPoint("New", symbol: "sparkles")], of: "2027.1.0")
        #expect(!module.isReading && module.compactPriority == .elevated)
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["MANTLE_PERFORMANCE"] != nil))
    func updatesWithoutDroppingFrames() async throws {
        let module = UpdateModule()
        let stage = try NotchStage(adding: [module])
        defer { stage.panel.close() }
        try await Task.sleep(for: .seconds(0.5))
        let recorder = try #require(FrameRecorder(screen: .main))
        recorder.begin("offer")
        module.offer("2027.1.0") { _ in }
        stage.model.setHasAlert(true)
        try await Task.sleep(for: .seconds(1))
        recorder.begin("loading")
        module.reply(true)
        for step in 1...10 {
            module.load(Double(step) / 10)
            try await Task.sleep(for: .milliseconds(120))
        }
        recorder.begin("installing")
        await module.install()
        recorder.begin("updated")
        await module.celebrate("2027.1.0")
        stage.model.setHasAlert(false)
        try await Task.sleep(for: .seconds(0.6))
        let result = recorder.stop()
        print("PERF update: \(result.frames) frames, dropped \(result.dropped) \(recorder.drops)")
    }
}
