import AppKit
import Testing
@testable import MediaFeature

@MainActor
struct WaveformTests {
    private func bars(of view: WaveformLayerView) -> [CALayer] {
        view.layer?.sublayers?.first?.mask?.sublayers ?? []
    }

    @Test func animatesOnlyWhilePlaying() {
        let view = WaveformLayerView(frame: NSRect(x: 0, y: 0, width: 22, height: 16))
        view.layout()
        view.update(isPlaying: true, isAnimated: true, color: .white)
        #expect(bars(of: view).count == 6)
        #expect(bars(of: view).allSatisfy { $0.animation(forKey: "wave") is CAKeyframeAnimation })

        view.update(isPlaying: false, isAnimated: true, color: .white)
        #expect(bars(of: view).allSatisfy { !($0.animation(forKey: "wave") is CAKeyframeAnimation) })
        #expect(bars(of: view).allSatisfy { $0.bounds.height == $0.bounds.width })
    }

    @Test func staysStillWithReduceMotion() {
        let view = WaveformLayerView(frame: NSRect(x: 0, y: 0, width: 22, height: 16))
        view.layout()
        view.update(isPlaying: true, isAnimated: false, color: .white)
        #expect(bars(of: view).allSatisfy { $0.animation(forKey: "wave") == nil })
        #expect(bars(of: view).contains { $0.bounds.height > $0.bounds.width })
    }
}
