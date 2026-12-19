import AppKit
import MantleCore
import SwiftUI
import Testing
@testable import ClipboardFeature
@testable import MantleWindow
@testable import StatusFeature

/// Run in release with `MANTLE_PERFORMANCE=1`; numbers from debug builds or a
/// busy machine mean little, so these stay out of normal runs.
@MainActor
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["MANTLE_PERFORMANCE"] != nil))
struct PerformanceTests {
    private func processorTime() -> Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        let user = Double(usage.ru_utime.tv_sec) + Double(usage.ru_utime.tv_usec) / 1e6
        let system = Double(usage.ru_stime.tv_sec) + Double(usage.ru_stime.tv_usec) / 1e6
        return user + system
    }

    /// Share of one core used over an interval.
    private func load(for duration: Duration) async throws -> Double {
        let clock = ContinuousClock()
        let start = clock.now
        let before = processorTime()
        try await Task.sleep(for: duration)
        return (processorTime() - before) / ((clock.now - start) / .seconds(1))
    }

    @Test func restsWhileMusicPlays() async throws {
        let stage = try NotchStage()
        defer { stage.panel.close() }
        try await Task.sleep(for: .seconds(1))
        let closed = try await load(for: .seconds(5))
        stage.model.open()
        try await Task.sleep(for: .seconds(1))
        let open = try await load(for: .seconds(5))
        print("PERF closed \(closed.formatted(.percent.precision(.fractionLength(2)))), open \(open.formatted(.percent.precision(.fractionLength(2))))")
        #expect(closed < 0.01)
        #expect(open < 0.03)
    }

    @Test func opensAndClosesWithoutDroppingFrames() async throws {
        let stage = try NotchStage()
        defer { stage.panel.close() }
        try await Task.sleep(for: .seconds(1))
        let recorder = try #require(FrameRecorder(screen: .main))
        let before = processorTime()
        for _ in 0..<10 {
            stage.model.open()
            try await Task.sleep(for: .milliseconds(600))
            stage.model.close()
            try await Task.sleep(for: .milliseconds(600))
        }
        let load = (processorTime() - before) / 12
        let result = recorder.stop()
        print("PERF \(result.frames) frames at \(result.rate.formatted(.number.precision(.fractionLength(0)))) Hz, dropped \(result.dropped), longest \((result.longest * 1000).formatted(.number.precision(.fractionLength(1)))) ms, CPU \(load.formatted(.percent.precision(.fractionLength(1))))")
        #expect(result.frames > 300)
        #expect(result.dropped == 0)
    }

    @Test func clipboardFollowsTheKeyboardWithoutDroppingFrames() async throws {
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        let clipboard = ClipboardModule(pasteboard: pasteboard)
        for text in (0..<20).map({ "Copied line \($0)" }) + ["#34C759", "#FF9500"] {
            pasteboard.clearContents()
            pasteboard.setString(text, forType: .string)
            clipboard.captureIfChanged()
        }
        clipboard.section = .text
        let stage = try NotchStage(adding: [clipboard])
        defer { stage.panel.close() }
        stage.registry.select(clipboard.id)
        stage.model.adopt(clipboard)
        try await Task.sleep(for: .seconds(1))
        func measure(_ phase: String, _ body: () async throws -> Void) async throws {
            let recorder = try #require(FrameRecorder(screen: .main))
            try await body()
            let result = recorder.stop()
            print("PERF clipboard \(phase): \(result.frames) frames, dropped \(result.dropped), longest \((result.longest * 1000).formatted(.number.precision(.fractionLength(1)))) ms")
            #expect(result.frames > 20)
            #expect(result.dropped == 0, "\(phase)")
        }
        func press(_ keys: [NotchKey]) async throws {
            for key in keys {
                _ = clipboard.handle(key)
                try await Task.sleep(for: .milliseconds(120))
            }
        }
        for round in 1...3 {
            try await measure("\(round) opening") {
                clipboard.setKeyboardActive(true)
                stage.model.open()
                try await Task.sleep(for: .milliseconds(700))
            }
            try await measure("\(round) rows") { try await press(Array(repeating: .down, count: 8)) }
            try await measure("\(round) sections") { try await press([.right, .right, .down, .left, .left]) }
            try await measure("\(round) closing") {
                stage.model.close()
                clipboard.setKeyboardActive(false)
                try await Task.sleep(for: .milliseconds(600))
            }
        }
    }

    @Test func accessoryEventsOpenWithoutDroppingFrames() async throws {
        let defaults = try #require(UserDefaults(suiteName: "mantle.tests.\(UUID().uuidString)"))
        let settings = MantleSettings(defaults: defaults)
        let status = StatusModule()
        let registry = ModuleRegistry(modules: [status], settings: settings)
        let model = try NotchStage().model
        let panel = NotchPanel(contentRect: NSRect(origin: .zero, size: NotchScreenCoordinator.canvasSize))
        panel.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopWindow)) - 1)
        panel.contentView = NSHostingView(rootView: NotchSurface(model: model) { EmptyView() } alert: {
            AlertView(registry: registry)
        } expanded: { EmptyView() } tabBar: { EmptyView() })
        panel.orderFrontRegardless()
        defer { panel.close() }
        try await Task.sleep(for: .seconds(1))
        for name in ["first", "second"] {
            for (phase, length) in [("opening", 450), ("model", 2500)] {
                let recorder = try #require(FrameRecorder(screen: .main))
                if phase == "opening" {
                    status.announce(.connected(Accessory(kind: .headphones, name: name)))
                    model.setHasAlert(true)
                }
                try await Task.sleep(for: .milliseconds(length))
                let result = recorder.stop()
                print("PERF \(name) event, \(phase): \(result.frames) frames, dropped \(result.dropped), longest \((result.longest * 1000).formatted(.number.precision(.fractionLength(1)))) ms")
                #expect(result.dropped == 0)
            }
            model.setHasAlert(false)
            try await Task.sleep(for: .seconds(1))
        }
    }
}

/// Counts display refreshes the main thread was too busy to answer.
@MainActor
final class FrameRecorder: NSObject {
    private var link: CADisplayLink?
    private var last: CFTimeInterval?
    private var gaps: [CFTimeInterval] = []
    private var step = (name: "", start: CACurrentMediaTime())
    /// Where frames were dropped, as "step +time".
    private(set) var drops: [String] = []
    private let interval: CFTimeInterval

    init?(screen: NSScreen?) {
        guard let screen, screen.maximumFramesPerSecond > 0 else { return nil }
        interval = 1 / Double(screen.maximumFramesPerSecond)
        super.init()
        link = screen.displayLink(target: self, selector: #selector(tick))
        link?.add(to: .main, forMode: .common)
    }

    @objc private func tick(_ link: CADisplayLink) {
        let now = CACurrentMediaTime()
        if let last {
            gaps.append(now - last)
            if ((now - last) / interval).rounded() > 1 {
                drops.append("\(step.name) +\(Int((now - step.start) * 1000)) ms")
            }
        }
        last = now
    }

    func begin(_ name: String) { step = (name, CACurrentMediaTime()) }

    func stop() -> (frames: Int, rate: Double, dropped: Int, longest: CFTimeInterval) {
        link?.invalidate()
        let dropped = gaps.reduce(0) { $0 + max(0, Int(($1 / interval).rounded()) - 1) }
        return (gaps.count, 1 / interval, dropped, gaps.max() ?? 0)
    }
}
