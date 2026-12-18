import AppKit
import SwiftUI

/// Six bars that rise and fall while media plays and settle into dots when it
/// pauses, like the system playing indicator.
///
/// The motion is decorative and does not follow the audio. Core Animation runs
/// it in the render server, so the app does no work per frame.
struct WaveformView: NSViewRepresentable {
    let isPlaying: Bool
    let tint: Color
    let height: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> WaveformLayerView { WaveformLayerView() }

    func updateNSView(_ view: WaveformLayerView, context: Context) {
        let color = tint.resolve(in: context.environment).cgColor
        view.update(isPlaying: isPlaying, isAnimated: !reduceMotion, color: color)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: WaveformLayerView, context: Context) -> CGSize? {
        CGSize(width: height * WaveformLayerView.aspectRatio, height: height)
    }
}

final class WaveformLayerView: NSView {
    static let aspectRatio: CGFloat = 1.4
    private static let animationKey = "wave"

    /// Resting height and the heights each bar moves through. The durations
    /// share no common factor, so the pattern does not visibly repeat.
    private static let bars: [(still: CGFloat, path: [CGFloat], duration: CFTimeInterval)] = [
        (0.45, [0.30, 0.62, 0.38, 0.50], 1.13),
        (0.40, [0.45, 0.28, 0.70, 0.36], 0.97),
        (0.85, [0.90, 0.50, 0.75, 0.42], 1.27),
        (1.00, [0.55, 1.00, 0.62, 0.86], 1.07),
        (0.70, [0.72, 0.40, 0.88, 0.52], 1.19),
        (0.28, [0.24, 0.46, 0.30, 0.38], 0.89),
    ]

    private let gradient = CAGradientLayer()
    private let barLayers = bars.map { _ in CALayer() }
    private var isPlaying = false
    private var isAnimated = true

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        let mask = CALayer()
        for bar in barLayers {
            bar.backgroundColor = .black
            bar.cornerCurve = .continuous
            mask.addSublayer(bar)
        }
        gradient.mask = mask
        gradient.startPoint = CGPoint(x: 0.5, y: 0)
        gradient.endPoint = CGPoint(x: 0.5, y: 1)
        layer?.addSublayer(gradient)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func update(isPlaying: Bool, isAnimated: Bool, color: CGColor) {
        gradient.colors = [color.copy(alpha: 0.65) ?? color, color]
        guard isPlaying != self.isPlaying || isAnimated != self.isAnimated else { return }
        self.isPlaying = isPlaying
        self.isAnimated = isAnimated
        applyHeights(animated: true)
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradient.frame = bounds
        gradient.mask?.frame = bounds
        let count = CGFloat(barLayers.count)
        // Bars are twice as wide as the gaps between them.
        let gap = bounds.width / (count * 3 - 1)
        for (index, bar) in barLayers.enumerated() {
            bar.cornerRadius = gap
            bar.position = CGPoint(x: gap + CGFloat(index) * gap * 3, y: bounds.midY)
            bar.bounds.size.width = gap * 2
        }
        CATransaction.commit()
        applyHeights(animated: false)
    }

    /// Core Animation drops running animations when a layer leaves its window.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil { applyHeights(animated: false) }
    }

    private func applyHeights(animated: Bool) {
        guard bounds.height > 0, bounds.width > 0 else { return }
        for (layer, bar) in zip(barLayers, Self.bars) {
            let dot = layer.bounds.width
            let resting = isPlaying ? max(dot, bar.still * bounds.height) : dot
            let current = layer.presentation()?.bounds.height ?? resting
            layer.removeAnimation(forKey: Self.animationKey)

            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.bounds.size.height = resting
            CATransaction.commit()

            if isPlaying, isAnimated {
                let heights = bar.path.map { max(dot, $0 * bounds.height) }
                let wave = CAKeyframeAnimation(keyPath: "bounds.size.height")
                wave.values = heights + [heights[0]]
                wave.calculationMode = .cubic
                wave.duration = bar.duration
                wave.repeatCount = .infinity
                // Smooth motion does not need more than this, even on 120 Hz displays.
                wave.preferredFrameRateRange = CAFrameRateRange(minimum: 24, maximum: 60, preferred: 30)
                layer.add(wave, forKey: Self.animationKey)
            } else if animated, isAnimated {
                let settle = CABasicAnimation(keyPath: "bounds.size.height")
                settle.fromValue = current
                settle.toValue = resting
                settle.duration = 0.25
                settle.timingFunction = CAMediaTimingFunction(name: .easeOut)
                layer.add(settle, forKey: Self.animationKey)
            }
        }
    }
}
