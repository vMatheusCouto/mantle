import Foundation
import Testing
@testable import MantleCore

@MainActor
struct SwipeTests {
    private func model() throws -> NotchModel {
        let settings = MantleSettings(defaults: try #require(UserDefaults(suiteName: "mantle.tests.\(UUID().uuidString)")))
        settings.opensOnHover = false
        return NotchModel(geometry: NotchGeometry(
            screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 982), safeAreaTop: 38,
            auxiliaryLeftWidth: 662, auxiliaryRightWidth: 662, menuBarHeight: 38
        ), settings: settings)
    }

    @Test func answersOncePerTouch() {
        var tracker = SwipeTracker(), found: [Swipe] = []
        for _ in 0..<30 { if let swipe = tracker.move(by: CGSize(width: -10, height: 1)) { found.append(swipe) } }
        #expect(found == [.left])
        tracker = SwipeTracker()
        for _ in 0..<30 { #expect(tracker.move(by: CGSize(width: 10, height: 10)) == nil) }
    }

    @Test func sidewaysChangesTheSongAndLeavesTheNotchClosed() throws {
        let model = try model()
        var skips: [Bool] = []
        model.onSidewaysSwipe = { skips.append($0); return true }
        for step in [-8, 8] as [CGFloat] {
            model.swipeBegan()
            model.swipeMoved(by: CGSize(width: step, height: 0))
            #expect(model.pull.width * step > 0)
            for _ in 0..<10 { model.swipeMoved(by: CGSize(width: step, height: 0)) }
            model.swipeEnded()
            #expect(model.pull == .zero)
        }
        #expect(skips == [true, false] && model.presentation == .idle)
    }

    @Test func theOpenNotchFollowsAndDecidesAtTheEnd() throws {
        let model = try model()
        var offsets: [CGFloat] = [], ends: [CGFloat] = []
        model.onSidewaysDrag = { offsets.append($0); return false }
        model.onSidewaysDragEnd = { ends.append($0); return false }
        model.open()
        model.swipeBegan()
        for step in 1...10 { model.swipeMoved(by: CGSize(width: -10, height: -3), at: Double(step) * 0.01) }
        #expect(offsets.last == -100 && ends.isEmpty && model.presentation == .expanded)
        model.swipeEnded(at: 0.11)
        #expect(ends.count == 1 && ends[0] < -900)
        // Fingers that rest before they leave were not flicking.
        model.swipeBegan()
        for step in 1...10 { model.swipeMoved(by: CGSize(width: -10, height: 0), at: Double(step) * 0.01) }
        model.swipeEnded(at: 0.5)
        #expect(ends.last == 0)
    }

    @Test func downOpensAndUpCloses() throws {
        let model = try model(), closed = model.bodySize
        model.swipeBegan()
        model.swipeMoved(by: CGSize(width: 0, height: 12))
        #expect(model.bodySize.height > closed.height && model.presentation == .idle)
        for _ in 0..<4 { model.swipeMoved(by: CGSize(width: 0, height: 12)) }
        #expect(model.presentation == .expanded && model.pull == .zero)
        model.swipeEnded()
        model.swipeBegan()
        for _ in 0..<4 { model.swipeMoved(by: CGSize(width: 0, height: -12)) }
        #expect(model.presentation == .idle)
    }
}
