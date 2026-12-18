import CoreGraphics
import Foundation
import Testing
@testable import MantleCore

struct NotchStateMachineTests {
    @Test func activityTogglesCompact() {
        var machine = NotchStateMachine()
        machine.handle(.activityChanged(isActive: true))
        #expect(machine.presentation == .compact)
        machine.handle(.activityChanged(isActive: false))
        #expect(machine.presentation == .idle)
    }

    @Test func closingReturnsToTheCurrentActivity() {
        var machine = NotchStateMachine()
        machine.handle(.open)
        machine.handle(.activityChanged(isActive: true))
        #expect(machine.presentation == .expanded)
        machine.handle(.close)
        #expect(machine.presentation == .compact)
    }

    @Test func peekNeverInterruptsTheExpandedPanel() {
        var machine = NotchStateMachine()
        machine.handle(.open)
        machine.handle(.peekBegan)
        machine.handle(.peekEnded)
        #expect(machine.presentation == .expanded)
    }
}

@MainActor
struct NotchModelTests {
    private func makeModel(hoverDelay: Double) throws -> NotchModel {
        let suite = "mantle.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        let settings = MantleSettings(defaults: defaults)
        settings.hoverDelay = hoverDelay
        let geometry = NotchGeometry(
            screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 982),
            safeAreaTop: 38,
            auxiliaryLeftWidth: 662,
            auxiliaryRightWidth: 662,
            menuBarHeight: 38
        )
        return NotchModel(geometry: geometry, settings: settings)
    }

    private func wait(until condition: () -> Bool) async throws {
        for _ in 0..<500 where !condition() { try await Task.sleep(for: .milliseconds(10)) }
        #expect(condition())
    }

    @Test func hoverOpensAndLeavingCloses() async throws {
        let model = try makeModel(hoverDelay: 0.01)
        model.pointerEntered()
        try await wait { model.presentation == .expanded }
        model.pointerExited()
        try await wait { model.presentation == .idle }
    }

    @Test func leavingBeforeTheDelayKeepsItClosed() async throws {
        let model = try makeModel(hoverDelay: 0.05)
        model.pointerEntered()
        model.pointerExited()
        try await Task.sleep(for: .milliseconds(150))
        #expect(model.presentation == .idle)
    }

    @Test func revealedTabsHideAgainAfterClosing() throws {
        let model = try makeModel(hoverDelay: 0)
        model.adopt(StubModule(id: "a"))
        model.open()
        let height = model.bodySize.height
        model.toggleTabs()
        #expect(model.showsTabs)
        #expect(model.bodySize.height == height + NotchModel.tabsHeight)
        model.close()
        #expect(!model.showsTabs)
    }

    @Test func compactGrowsOnlyHorizontally() throws {
        let model = try makeModel(hoverDelay: 0)
        let idle = model.bodySize
        model.setHasActivity(true)
        #expect(model.bodySize.height == idle.height)
        #expect(model.bodySize.width == idle.width + model.compactSlotWidth * 2)
    }
}
