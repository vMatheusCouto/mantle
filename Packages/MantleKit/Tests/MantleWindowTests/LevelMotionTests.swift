import AppKit
import ScreenCaptureKit
import SwiftUI
import Testing
@testable import MantleWindow
@testable import StatusFeature

/// Measures on screen how far the bar moves in each frame while a key is held.
@MainActor
@Suite(.enabled(if: ProcessInfo.processInfo.environment["MANTLE_MOTION_DIR"] != nil))
struct LevelMotionTests {
    @Observable final class Source { var value = 0.25 }

    private struct Bars: View {
        let source: Source
        var body: some View {
            LevelBar(level: Level(kind: .volume, value: source.value))
            .frame(width: 120, height: 80)
            .background(.black)
            .environment(\.colorScheme, .dark)
        }
    }

    @Test func barGlidesWhileAKeyIsHeld() async throws {
        let source = Source()
        let panel = NotchPanel(contentRect: NSRect(x: 0, y: 0, width: 120, height: 80))
        panel.contentView = NSHostingView(rootView: Bars(source: source))
        panel.ignoresMouseEvents = true
        panel.orderFrontRegardless()
        defer { panel.close() }
        try await Task.sleep(for: .milliseconds(500))
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        let window = try #require(content.windows.first { $0.windowID == CGWindowID(panel.windowNumber) })
        let configuration = SCStreamConfiguration()
        configuration.width = 480
        configuration.height = 320
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: 60)
        configuration.showsCursor = false
        let recorder = Recorder()
        let stream = SCStream(filter: SCContentFilter(desktopIndependentWindow: window), configuration: configuration, delegate: nil)
        try stream.addStreamOutput(recorder, type: .screen, sampleHandlerQueue: recorder.queue)
        try await stream.startCapture()
        try await Task.sleep(for: .milliseconds(300))
        for _ in 0..<8 {
            source.value += 0.0625
            try await Task.sleep(for: .milliseconds(90))
        }
        let end = CACurrentMediaTime()
        try await Task.sleep(for: .milliseconds(600))
        try await stream.stopCapture()
        let frames = recorder.queue.sync { recorder.frames }
        let widths = frames.map { fill(of: $0.image) }
        // Half the bar, at two pixels per point.
        let travel = LevelBar.width
        let arrived = try #require(Array(zip(frames, widths)).last { $0.0.time <= end + 0.1 }).1
        #expect(CGFloat(arrived - widths[0]) > travel * 0.95, "The bar keeps up with the key")
        // One press is an eighth of the way. No frame may cover most of it.
        #expect(CGFloat(try #require(zip(widths, widths.dropFirst()).map { $1 - $0 }.max())) < travel / 8 * 0.6)
    }

    /// White pixels in the widest row.
    private func fill(of image: CGImage) -> Int {
        guard let data = image.dataProvider?.data, let bytes = CFDataGetBytePtr(data) else { return 0 }
        return (0..<image.height).map { row in
            (0..<image.width).count { bytes[row * image.bytesPerRow + $0 * 4] > 200 }
        }.max() ?? 0
    }
}
