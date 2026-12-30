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

    @Test func alertsNeverInterruptTheExpandedPanel() {
        var machine = NotchStateMachine()
        machine.handle(.open)
        machine.handle(.alertChanged(isActive: true))
        machine.handle(.alertChanged(isActive: false))
        #expect(machine.presentation == .expanded)
    }

    @Test func alertsReturnToTheActivityAndEndOnceOpened() {
        var machine = NotchStateMachine()
        machine.handle(.activityChanged(isActive: true))
        machine.handle(.alertChanged(isActive: true))
        #expect(machine.presentation == .peek)
        machine.handle(.alertChanged(isActive: false))
        #expect(machine.presentation == .compact)
        machine.handle(.alertChanged(isActive: true))
        machine.handle(.open)
        machine.handle(.close)
        #expect(machine.presentation == .compact)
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

    @Test func pointingAtAShortEventKeepsItsButtons() async throws {
        let model = try makeModel(hoverDelay: 0)
        model.setHasAlert(true)
        model.pointerEntered()
        try await Task.sleep(for: .milliseconds(100))
        #expect(model.presentation == .peek)
    }

    @Test func hoverAreaCoversTheTabBarOnlyWhileOpen() throws {
        let model = try makeModel(hoverDelay: 0)
        #expect(model.hoverSize == model.bodySize)
        model.open()
        #expect(model.hoverSize.height == model.bodySize.height + NotchModel.tabBarSpacing + NotchModel.tabBarHeight)
    }

    @Test func strayingForAMomentKeepsItOpen() async throws {
        let model = try makeModel(hoverDelay: 0)
        #expect(model.hoverMargin == 0, "Closed, it only answers on the notch itself")
        model.pointerEntered()
        model.open()
        #expect(model.hoverMargin > 10)
        model.pointerExited()
        // Without a pause, as a busy Mac may take longer than the notch waits.
        await Task.yield()
        #expect(model.presentation == .expanded)
        model.pointerEntered()
        try await Task.sleep(for: .milliseconds(500))
        #expect(model.presentation == .expanded)
    }

    @Test func waitsForButtonsMenusAndTyping() async throws {
        let model = try makeModel(hoverDelay: 0)
        var isBusy = true
        model.isBusy = { isBusy }
        model.open()
        model.pointerExited()
        try await Task.sleep(for: .milliseconds(800))
        #expect(model.presentation == .expanded)
        isBusy = false
        try await wait { model.presentation == .idle }
        model.isHeld = true
        model.open()
        model.pointerExited()
        try await Task.sleep(for: .milliseconds(600))
        #expect(model.presentation == .expanded)
        model.isHeld = false
        try await wait { model.presentation == .idle }
    }

    @Test func aShortEventStaysUnderThePointer() async throws {
        let model = try makeModel(hoverDelay: 0), news = Announcement<Int>()
        news.show(1, for: .milliseconds(100))
        model.setHasAlert(true)
        model.pointerEntered()
        try await Task.sleep(for: .milliseconds(500))
        #expect(news.value == 1)
        model.pointerExited()
        try await wait { news.value == nil }
    }

    @Test func compactGrowsOnlyHorizontally() throws {
        let model = try makeModel(hoverDelay: 0)
        let idle = model.bodySize
        model.setHasActivity(true)
        // Reaches the bottom of the menu bar.
        #expect(model.bodySize.height == idle.height + 1)
        #expect(model.bodySize.width == idle.width + model.compactSlotWidth * 2)
    }
}

@MainActor
struct AppearanceSettingsTests {
    @Test func savedValuesReturnWithinTheirLimits() throws {
        let defaults = try #require(UserDefaults(suiteName: "mantle.tests.\(UUID().uuidString)"))
        #expect(MantleSettings(defaults: defaults).panelWidth == 400)
        MantleSettings(defaults: defaults).panelWidth = 420
        #expect(MantleSettings(defaults: defaults).panelWidth == 420)
        defaults.set(9000.0, forKey: "panelWidth")
        defaults.set(-3.0, forKey: "backgroundBlurStrength")
        #expect(MantleSettings(defaults: defaults).panelWidth == MantleSettings.panelWidthRange.upperBound)
        #expect(MantleSettings(defaults: defaults).backgroundBlurStrength == 0)
    }
}

@MainActor
struct NotchOpeningTests {
    @Test func choosesItsTabRightBeforeOpening() async throws {
        let settings = MantleSettings(defaults: try #require(UserDefaults(suiteName: "mantle.tests.\(UUID().uuidString)")))
        settings.opensOnHover = true
        settings.hoverDelay = 0.01
        let model = NotchModel(geometry: NotchGeometry(
            screenFrame: CGRect(x: 0, y: 0, width: 1470, height: 956), safeAreaTop: 32,
            auxiliaryLeftWidth: 645, auxiliaryRightWidth: 646, menuBarHeight: 33
        ), settings: settings)
        var seen: [NotchPresentation] = []
        model.onWillOpen = { [unowned model] in seen.append(model.presentation) }
        model.setHasActivity(true)
        model.pointerEntered()
        for _ in 0..<100 where model.presentation != .expanded { try await Task.sleep(for: .milliseconds(20)) }
        #expect(model.presentation == .expanded)
        // Already open, so there is nothing to choose.
        model.open()
        #expect(seen == [.compact])
    }
}
