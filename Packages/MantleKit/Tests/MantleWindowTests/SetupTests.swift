import AppKit
import MantleCore
import SwiftUI
import Testing
@testable import CalendarFeature
@testable import ClipboardFeature
@testable import MantleWindow
@testable import SetupFeature
@testable import ShelfFeature
@testable import StatusFeature
@testable import TimerFeature

@MainActor
@Suite(.serialized)
struct SetupTests {
    private static let screen = CGRect(x: 0, y: 0, width: 1470, height: 956)

    private func notch() -> StageNotch {
        StageNotch(geometry: NotchGeometry(
            screenFrame: Self.screen, safeAreaTop: 32, auxiliaryLeftWidth: 645, auxiliaryRightWidth: 646, menuBarHeight: 32
        ))
    }

    @Test(arguments: SetupStep.allCases)
    func everyStepShows(_ step: SetupStep) async throws {
        let defaults = try #require(UserDefaults(suiteName: "mantle.tests.\(UUID().uuidString)"))
        let settings = MantleSettings(defaults: defaults)
        let calendar = CalendarModule(settings: settings), levels = LevelsModule(settings: settings)
        let registry = ModuleRegistry(
            modules: [TimerModule(), calendar, ShelfModule(defaults: defaults), ClipboardModule(pasteboard: .withUniqueName()), StatusModule(), levels],
            settings: settings
        )
        let view = SetupView(settings: settings, registry: registry, calendar: calendar, levels: levels, notch: notch(), step: step) {}
        let window = StageWindow(frame: Self.screen)
        window.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopWindow)) - 1)
        let content = NSHostingView(rootView: view)
        content.sizingOptions = []
        window.contentView = content
        window.orderFrontRegardless()
        defer { window.close() }
        try await Task.sleep(for: .seconds(4.5))
        #expect(content.fittingSize.height <= Self.screen.height)
        try capture(window, named: "stage-\(step.rawValue)-\(step)")
        #expect(settings.optedInModuleIDs.isEmpty && !settings.progressiveBlur, "Looking changes nothing")
        try await expectSpokenNames(in: content, panel: "\(step)")
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["MANTLE_PERFORMANCE"] != nil), arguments: SetupStep.allCases)
    func playsWithoutDroppingFrames(_ step: SetupStep) async throws {
        let defaults = try #require(UserDefaults(suiteName: "mantle.tests.\(UUID().uuidString)"))
        let settings = MantleSettings(defaults: defaults)
        let calendar = CalendarModule(settings: settings), levels = LevelsModule(settings: settings)
        let registry = ModuleRegistry(modules: [TimerModule(), calendar, levels], settings: settings)
        let window = StageWindow(frame: Self.screen)
        window.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopWindow)) - 1)
        window.contentView = NSHostingView(rootView: SetupView(
            settings: settings, registry: registry, calendar: calendar, levels: levels, notch: notch(), step: step
        ) {})
        window.orderFrontRegardless()
        defer { window.close() }
        try await Task.sleep(for: .seconds(0.5))
        let recorder = try #require(FrameRecorder(screen: .main))
        recorder.begin("\(step)")
        try await Task.sleep(for: .seconds(5))
        let result = recorder.stop()
        print("PERF setup \(step): \(result.frames) frames, dropped \(result.dropped) \(recorder.drops)")
        #expect(result.dropped == 0)
    }

    @Test func thePointerOpensTheNotchOnlyAtTheEnd() async throws {
        let notch = notch()
        for (step, opens) in [(SetupStep.hello, false), (.finish, true)] {
            let scene = Task { await notch.perform(step, reduceMotion: false) }
            await scene.value
            notch.pointerMoved(to: CGPoint(x: 20, y: 10))
            try await Task.sleep(for: .seconds(1))
            #expect((notch.model.presentation == .expanded) == opens)
            notch.pointerMoved(to: nil)
            #expect(!notch.model.isPointerInside)
        }
    }

    @Test func theNotchRestsBetweenSteps() async throws {
        let notch = notch()
        let scene = Task { await notch.perform(.calendar, reduceMotion: false) }
        try await Task.sleep(for: .seconds(1.5))
        #expect(notch.model.presentation == .peek)
        scene.cancel()
        await notch.perform(.choose, reduceMotion: false)
        #expect(notch.model.presentation == .idle)
    }
}
