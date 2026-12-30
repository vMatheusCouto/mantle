import AppKit
import QuartzCore
import SwiftUI

/// Light that drifts slowly. Core Animation moves it, so Mantle itself does
/// nothing while it is on screen.
struct GlowLayers: NSViewRepresentable {
    let picture: CGImage?
    let isMoving: Bool

    func makeNSView(context: Context) -> GlowLayerView { GlowLayerView() }

    func updateNSView(_ view: GlowLayerView, context: Context) {
        view.show(picture)
        view.setMoving(isMoving)
    }
}

final class GlowLayerView: NSView {
    /// Stretched to the panel, which changes size as it opens.
    private static let stageSize = CGSize(width: 424, height: 172)
    let stage = CALayer()
    private var picture: CGImage?
    /// Fades, while what is in it drifts, as a pause stops only that.
    private(set) var scene: CALayer?
    private var drifting: CALayer? { scene?.sublayers?.first }
    private var isMoving = true

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = true
        stage.anchorPoint = .zero
        stage.bounds = CGRect(origin: .zero, size: Self.stageSize)
        layer?.addSublayer(stage)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        stage.position = .zero
        stage.transform = CATransform3DMakeScale(bounds.width / Self.stageSize.width, bounds.height / Self.stageSize.height, 1)
        CATransaction.commit()
    }

    func show(_ picture: CGImage?) {
        guard picture !== self.picture else { return }
        self.picture = picture
        let old = scene
        scene = picture.map { Self.scene(for: $0) }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let scene {
            stage.addSublayer(scene)
            if !isMoving { drifting?.speed = 0 }
            if old != nil { scene.add(Self.fade(from: 0, to: 1), forKey: "fade") }
        }
        if let old {
            old.opacity = 0
            CATransaction.setCompletionBlock { old.removeFromSuperlayer() }
            old.add(Self.fade(from: 1, to: 0), forKey: "fade")
        }
        CATransaction.commit()
    }

    func setMoving(_ isMoving: Bool) {
        guard isMoving != self.isMoving else { return }
        self.isMoving = isMoving
        guard let drifting else { return }
        let now = drifting.convertTime(CACurrentMediaTime(), from: nil)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if isMoving {
            drifting.speed = 1
            drifting.timeOffset = 0
            drifting.beginTime = 0
            drifting.beginTime = drifting.convertTime(CACurrentMediaTime(), from: nil) - now
        } else {
            drifting.speed = 0
            drifting.timeOffset = now
        }
        CATransaction.commit()
    }

    private static func fade(from: Float, to: Float) -> CABasicAnimation {
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = from
        fade.toValue = to
        fade.duration = 1.1
        fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        return fade
    }

    private static func scene(for picture: CGImage) -> CALayer {
        let scene = CALayer(), drifting = CALayer(), size = stageSize
        scene.frame = CGRect(origin: .zero, size: size)
        drifting.frame = scene.frame
        scene.addSublayer(drifting)
        let layer = CALayer()
        layer.contents = picture
        layer.contentsGravity = .resize
        layer.magnificationFilter = .linear
        layer.bounds = CGRect(x: 0, y: 0, width: size.width * 1.5, height: size.height * 1.15)
        layer.position = CGPoint(x: size.width / 2, y: size.height * 0.36)
        drift(layer, "position.x", by: size.width * 0.13, period: 12)
        drift(layer, "position.y", by: size.height * 0.07, period: 17)
        drift(layer, "transform.rotation.z", by: 0.08, period: 22)
        drift(layer, "transform.scale", by: 0.07, period: 15)
        drifting.addSublayer(layer)
        return scene
    }

    /// Give each a different period, so it does not seem to repeat.
    private static func drift(_ layer: CALayer, _ key: String, by amount: CGFloat, period: Double) {
        let drift = CABasicAnimation(keyPath: key)
        drift.fromValue = -amount
        drift.toValue = amount
        drift.isAdditive = true
        drift.duration = period / 2
        drift.autoreverses = true
        drift.repeatCount = .infinity
        drift.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        drift.timeOffset = period * 0.3
        drift.isRemovedOnCompletion = false
        layer.add(drift, forKey: key)
    }
}
