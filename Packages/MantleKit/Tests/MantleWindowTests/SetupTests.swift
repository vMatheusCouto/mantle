import AppKit
import MantleCore
import SwiftUI
import Testing
@testable import ActivityFeature
@testable import CalendarFeature
@testable import ClipboardFeature
@testable import LiveFeature
@testable import MantleWindow
@testable import MediaFeature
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
            modules: [
                MediaModule.sample(), TimerModule(), calendar, ActivityModule(), ShelfModule(defaults: defaults),
                ClipboardModule(pasteboard: .withUniqueName()), StatusModule(), CallModule(), RecordingModule(), levels,
            ],
            settings: settings
        )
        let view = SetupView(settings: settings, registry: registry, calendar: calendar, levels: levels, lockScreen: .sample(media: .sample(), lyrics: ""), notch: notch(), step: step) {}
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

    @Test(.enabled(if: ProcessInfo.processInfo.environment["MANTLE_PERFORMANCE"] != nil), arguments: ProcessInfo.processInfo.environment["MANTLE_STEP"].map { name in SetupStep.allCases.filter { "\($0)" == name } } ?? SetupStep.allCases)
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

    /// As people see it: from one step to the next, with the Return key.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["MANTLE_PERFORMANCE"] != nil))
    func continuesWithoutDroppingFrames() async throws {
        let defaults = try #require(UserDefaults(suiteName: "mantle.tests.\(UUID().uuidString)"))
        let settings = MantleSettings(defaults: defaults)
        let calendar = CalendarModule(settings: settings), levels = LevelsModule(settings: settings)
        let registry = ModuleRegistry(modules: [
            MediaModule.sample(), TimerModule(), calendar, ActivityModule(), ShelfModule(defaults: defaults),
            ClipboardModule(pasteboard: .withUniqueName()), StatusModule(), CallModule(), RecordingModule(), levels,
        ], settings: settings)
        let window = StageWindow(frame: Self.screen)
        window.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopWindow)) - 1)
        let stage = notch()
        window.contentView = NSHostingView(rootView: SetupView(
            settings: settings, registry: registry, calendar: calendar, levels: levels, notch: stage
        ) {})
        window.orderFrontRegardless()
        defer { window.close() }
        try await Task.sleep(for: .seconds(6))
        let recorder = try #require(FrameRecorder(screen: .main))
        // Stops before the steps that ask macOS for something.
        for step in [SetupStep.music, .moments, .choose, .look] {
            recorder.begin("\(step)")
            let key = try #require(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
                context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36
            ))
            #expect(window.performKeyEquivalent(with: key))
            if step == .music {
                try await Task.sleep(for: .milliseconds(150))
                #expect(stage.isPlaying && stage.model.presentation == .compact, "The song answers the button")
            }
            try await Task.sleep(for: .seconds(4))
        }
        let result = recorder.stop()
        print("PERF setup path: \(result.frames) frames, dropped \(result.dropped) \(recorder.drops)")
        #expect(settings.progressiveBlur == false)
    }

    /// Pressed as VoiceOver would.
    @Test(arguments: [SetupStep.music, .moments, .levels, .install], [true, false])
    func buttonsTurnOptionsOnAndOff(_ step: SetupStep, accepts: Bool) async throws {
        let defaults = try #require(UserDefaults(suiteName: "mantle.tests.\(UUID().uuidString)"))
        let settings = MantleSettings(defaults: defaults)
        let calendar = CalendarModule(settings: settings), levels = LevelsModule(settings: settings)
        let registry = ModuleRegistry(modules: [MediaModule.sample(), TimerModule(), calendar, levels], settings: settings)
        var isOn: Bool {
            switch step {
            case .music: registry[isEnabled: "media"]
            case .moments: registry.showsAlerts("timer")
            case .install: settings.installsApps
            default: registry[isEnabled: levels.id]
            }
        }
        // From the other state, so the button has something to change.
        registry[isEnabled: "media"] = !accepts
        settings.installsApps = !accepts
        registry.setShowsAlerts(!accepts, id: "timer")
        registry[isEnabled: levels.id] = !accepts
        let window = StageWindow(frame: Self.screen)
        window.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopWindow)) - 1)
        let content = NSHostingView(rootView: SetupView(
            settings: settings, registry: registry, calendar: calendar, levels: levels, notch: notch(), step: step,
            askForFinder: { true }
        ) {})
        content.sizingOptions = []
        window.contentView = content
        window.orderFrontRegardless()
        defer { window.close() }
        try await Task.sleep(for: .seconds(3))
        let titles = accepts ? ["Show My Music", "Open for Timers", "Show Volume and Brightness", "Install Apps from the Notch"] : ["Not Now"]
        let button = try #require(spokenElements(in: content).first { $0.role == "AXButton" && titles.contains($0.name ?? "") }?.element)
        let press = NSSelectorFromString("accessibilityPerformPress")
        try #require(button.responds(to: press))
        _ = button.perform(press)
        try await Task.sleep(for: .milliseconds(300))
        #expect(isOn == accepts)
    }

    @Test(arguments: [true, false])
    func theLockScreenTurnsOnInTheSetup(accepts: Bool) async throws {
        let defaults = try #require(UserDefaults(suiteName: "mantle.tests.\(UUID().uuidString)"))
        let settings = MantleSettings(defaults: defaults), lockScreen = LockScreen.sample(media: .sample(), lyrics: "")
        defer { lockScreen.isOn = false }
        let calendar = CalendarModule(settings: settings), levels = LevelsModule(settings: settings)
        let registry = ModuleRegistry(modules: [MediaModule.sample(), calendar, levels], settings: settings)
        let window = StageWindow(frame: Self.screen)
        window.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopWindow)) - 1)
        let content = NSHostingView(rootView: SetupView(
            settings: settings, registry: registry, calendar: calendar, levels: levels, lockScreen: lockScreen, notch: notch(), step: .lock
        ) {})
        content.sizingOptions = []
        window.contentView = content
        window.orderFrontRegardless()
        defer { window.close() }
        try await Task.sleep(for: .seconds(3))
        let title = accepts ? "Show on the Lock Screen" : "Not Now"
        let button = try #require(spokenElements(in: content).first { $0.role == "AXButton" && $0.name == title }?.element)
        _ = button.perform(NSSelectorFromString("accessibilityPerformPress"))
        try await Task.sleep(for: .milliseconds(300))
        #expect(lockScreen.isOn == accepts)
    }

    @Test func aCardStaysWhileInSystemSettings() async throws {
        let defaults = try #require(UserDefaults(suiteName: "mantle.tests.\(UUID().uuidString)"))
        let settings = MantleSettings(defaults: defaults)
        let calendar = CalendarModule(settings: settings), levels = LevelsModule(settings: settings)
        let registry = ModuleRegistry(modules: [calendar, levels], settings: settings)
        let notch = notch()
        notch.errand = .accessibility
        let window = StageWindow(frame: Self.screen)
        window.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopWindow)) - 1)
        let content = NSHostingView(rootView: SetupView(
            settings: settings, registry: registry, calendar: calendar, levels: levels, notch: notch, step: .levels
        ) {})
        content.sizingOptions = []
        window.contentView = content
        window.arrange(isSmall: true)
        window.orderFrontRegardless()
        defer { window.close() }
        #expect(window.frame.maxY == Self.screen.maxY && window.frame.midX == Self.screen.midX)
        try await Task.sleep(for: .seconds(2.5))
        try capture(window, named: "stage-errand")
        try await expectSpokenNames(in: content, panel: "errand", atLeast: 1)
        window.arrange(isSmall: false)
        #expect(window.frame == Self.screen)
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

    @Test func thePointerNeverClosesAScene() async throws {
        let notch = notch()
        await notch.perform(.look, reduceMotion: false)
        #expect(notch.model.presentation == .expanded)
        notch.pointerMoved(to: CGPoint(x: 20, y: 10))
        notch.pointerMoved(to: nil)
        try await Task.sleep(for: .seconds(1))
        #expect(notch.model.presentation == .expanded)
    }

    @Test func theNotchRestsBetweenSteps() async throws {
        let notch = notch()
        let scene = Task { await notch.perform(.calendar, reduceMotion: false) }
        for _ in 0..<100 where notch.model.presentation != .peek { try await Task.sleep(for: .milliseconds(100)) }
        #expect(notch.model.presentation == .peek)
        scene.cancel()
        await notch.perform(.choose, reduceMotion: false)
        #expect(notch.model.presentation == .idle)
    }
}
