import AppKit
import Testing
@testable import MantleWindow

@MainActor
struct BackdropTests {
    @Test func fadesFromTheNotchToTheEdges() {
        let size = BackdropPanel.size
        #expect(BackdropPanel.fade(x: 0, y: 0, size: size) == 1)
        #expect(BackdropPanel.fade(x: 0, y: size.height, size: size) == 0)
        #expect(BackdropPanel.fade(x: size.width / 2, y: 0, size: size) == 0)
        let near = BackdropPanel.fade(x: 0, y: size.height * 0.25, size: size)
        let far = BackdropPanel.fade(x: 0, y: size.height * 0.75, size: size)
        #expect(near > far)
    }

    @Test func neverInterceptsClicks() {
        let panel = BackdropPanel(contentRect: NSRect(origin: .zero, size: BackdropPanel.size))
        #expect(panel.ignoresMouseEvents)
        #expect(!panel.canBecomeKey)
    }
}
