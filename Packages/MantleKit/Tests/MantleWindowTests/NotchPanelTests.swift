import AppKit
import Testing
@testable import MantleWindow

@MainActor
struct NotchPanelTests {
    @Test func clearPartsLeaveClicksToTheMenuBar() async throws {
        let screen = try #require(NSScreen.main).frame
        let panel = NotchPanel(contentRect: NSRect(x: screen.midX - 100, y: screen.minY + 40, width: 200, height: 100))
        let body = NSView(frame: NSRect(x: 80, y: 40, width: 40, height: 40))
        body.wantsLayer = true
        body.layer?.backgroundColor = .black
        panel.contentView?.addSubview(body)
        defer { panel.close() }
        for isAway in [false, true, false] {
            panel.isAway = isAway
            #expect(panel.isVisible == !isAway)
        }
        try await Task.sleep(for: .milliseconds(600))
        let corner = NSPoint(x: panel.frame.minX + 10, y: panel.frame.minY + 10)
        #expect(NSWindow.windowNumber(at: corner, belowWindowWithWindowNumber: 0) != panel.windowNumber)
    }
}
