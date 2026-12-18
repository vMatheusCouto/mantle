import AppKit
import Testing
@testable import MantleWindow

@MainActor
struct ProgressiveBlurTests {
    /// Fails when a system update removes what the varying radius depends on.
    @Test func variesTheRadius() async throws {
        let panel = BackdropPanel(contentRect: NSRect(origin: .zero, size: BackdropPanel.size))
        panel.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopWindow)) - 1)
        panel.setShown(true, animated: false)
        defer { panel.close() }
        let view = try #require(panel.contentView as? ProgressiveBlurView)
        // The layers appear with the first drawing pass.
        for _ in 0..<200 where !view.isProgressive {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(view.isProgressive, "layers: \(outline(view.layer)), visible: \(panel.occlusionState.contains(.visible)), screens: \(NSScreen.screens.count)")
    }

    /// Says what the system built instead when the expectation fails.
    private func outline(_ layer: CALayer?) -> String {
        guard let layer else { return "none" }
        let children = (layer.sublayers ?? []).map { outline($0) }.joined(separator: ", ")
        return NSStringFromClass(type(of: layer)) + (children.isEmpty ? "" : "(\(children))")
    }
}
