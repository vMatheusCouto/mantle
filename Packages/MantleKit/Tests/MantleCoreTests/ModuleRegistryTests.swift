import Foundation
import Observation
import SwiftUI
import Testing
@testable import MantleCore

@MainActor
@Observable
final class StubModule: NotchModule {
    let id: String
    let title: LocalizedStringResource = "Stub"
    let symbolName = "circle"
    var compactPriority: ActivityPriority?
    private(set) var isRunning = false

    init(id: String, priority: ActivityPriority? = nil) {
        self.id = id
        compactPriority = priority
    }

    var compactLeading: some View { EmptyView() }
    var compactTrailing: some View { EmptyView() }
    var expanded: some View { EmptyView() }
    func start() { isRunning = true }
    func stop() { isRunning = false }
}

@MainActor
struct ModuleRegistryTests {
    private func makeRegistry(_ modules: [StubModule]) throws -> ModuleRegistry {
        let defaults = try #require(UserDefaults(suiteName: "mantle.tests.\(UUID().uuidString)"))
        return ModuleRegistry(modules: modules, settings: MantleSettings(defaults: defaults))
    }

    @Test func highestPriorityWinsAndTiesKeepOrder() throws {
        let first = StubModule(id: "a", priority: .normal)
        let second = StubModule(id: "b", priority: .normal)
        let registry = try makeRegistry([first, second])
        #expect(registry.activeModule?.id == "a")
        second.compactPriority = .critical
        #expect(registry.activeModule?.id == "b")
        second.compactPriority = nil
        #expect(registry.activeModule?.id == "a")
    }

    @Test func opensOnWhatTheClosedNotchShows() throws {
        let first = StubModule(id: "a"), music = StubModule(id: "b", priority: .normal), timer = StubModule(id: "c")
        let registry = try makeRegistry([first, music, timer])
        func open() -> String? { registry.prepareToOpen(); return registry.selectedModule?.id }
        #expect(open() == "b")
        // Looked at another tab, which does not count the next time.
        registry.select("a")
        registry.didClose()
        #expect(open() == "b")
        registry.didClose()
        timer.compactPriority = .elevated
        #expect(open() == "c")
        // Stays while open, even when it ends.
        timer.compactPriority = nil
        #expect(registry.selectedModule?.id == "c")
        registry.didClose()
        #expect(open() == "b")
        // With nothing to show, the last tab.
        registry.select("a")
        registry.didClose()
        music.compactPriority = nil
        #expect(open() == "a")
    }

    @Test func opensOnATabPickedForIt() throws {
        let registry = try makeRegistry([StubModule(id: "a"), StubModule(id: "b", priority: .normal)])
        registry.select("a")
        registry.prepareToOpen()
        #expect(registry.selectedModule?.id == "a")
        // Too long ago to be the reason for opening.
        registry.select("a")
        registry.prepareToOpen(at: .now + ModuleRegistry.pickLasts)
        #expect(registry.selectedModule?.id == "b")
    }

    @Test func disablingStopsTheModuleAndHidesIt() throws {
        let module = StubModule(id: "a", priority: .normal)
        let registry = try makeRegistry([module])
        registry.start()
        #expect(module.isRunning)
        registry.setEnabled(false, id: "a")
        #expect(!module.isRunning)
        #expect(registry.activeModule == nil)
        #expect(registry.selectedModule == nil)
        registry.setEnabled(true, id: "a")
        #expect(module.isRunning)
    }

    @Test func hiddenCompactModulesStayInThePanel() throws {
        let registry = try makeRegistry([StubModule(id: "a", priority: .normal)])
        registry.setShowsCompact(false, id: "a")
        #expect(registry.activeModule == nil)
        #expect(registry.enabledModules.map(\.id) == ["a"])
        registry.setShowsCompact(true, id: "a")
        #expect(registry.activeModule?.id == "a")
    }

    @Test func movedModulesKeepTheirOrderAndNewOnesComeLast() throws {
        let defaults = try #require(UserDefaults(suiteName: "mantle.tests.\(UUID().uuidString)"))
        let modules = ["a", "b", "c"].map { StubModule(id: $0) }
        let registry = ModuleRegistry(modules: modules, settings: MantleSettings(defaults: defaults))
        registry.moveModules(from: IndexSet(integer: 2), to: 0)
        #expect(registry.enabledModules.map(\.id) == ["c", "a", "b"])

        let updated = ModuleRegistry(modules: [StubModule(id: "new")] + modules, settings: MantleSettings(defaults: defaults))
        #expect(updated.orderedModules.map(\.id) == ["c", "a", "b", "new"])
    }

    @Test func selectionFollowsTheActiveModuleUntilPicked() throws {
        let registry = try makeRegistry([StubModule(id: "a"), StubModule(id: "b", priority: .normal)])
        #expect(registry.selectedModule?.id == "b")
        registry.select("a")
        #expect(registry.selectedModule?.id == "a")
    }
}
