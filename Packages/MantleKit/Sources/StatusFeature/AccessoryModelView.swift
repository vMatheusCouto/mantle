import AppKit
import SwiftUI

/// A system symbol with real depth. It turns into view once, then drifts.
struct AccessoryModelView: View {
    let symbolName: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        SolidSymbol(symbolName: symbolName, isAnimated: !reduceMotion)
            .accessibilityHidden(true)
    }
}

private struct SolidSymbol: NSViewRepresentable {
    let symbolName: String
    let isAnimated: Bool

    func makeNSView(context: Context) -> SolidSymbolView { SolidSymbolView(symbolName: symbolName, isAnimated: isAnimated) }
    func updateNSView(_ view: SolidSymbolView, context: Context) {}
}

/// Stacks thin slices of the symbol in 3D. Core Animation turns the stack in
/// the render server, so the animation costs the app nothing.
final class SolidSymbolView: NSView {
    private static let depth: CGFloat = 10
    private static let spacing: CGFloat = 0.5
    private static let restingAngle = -CGFloat.pi * 0.17

    private let symbolName: String
    private let isAnimated: Bool
    private let solid = CATransformLayer()

    init(symbolName: String, isAnimated: Bool) {
        self.symbolName = symbolName
        self.isAnimated = isAnimated
        super.init(frame: .zero)
        wantsLayer = true
        var perspective = CATransform3DIdentity
        perspective.m34 = -1 / 320
        layer?.sublayerTransform = CATransform3DRotate(perspective, 0.16, 1, 0, 0)
        layer?.addSublayer(solid)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        solid.position = CGPoint(x: bounds.midX, y: bounds.midY)
        CATransaction.commit()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window, solid.sublayers == nil else { return }
        build(scale: window.backingScaleFactor)
        solid.transform = CATransform3DMakeRotation(Self.restingAngle, 0, 1, 0)
        if isAnimated { animate() }
    }

    private func build(scale: CGFloat) {
        let face = image(scale: scale, top: 1, bottom: 0.8)
        let bevel = image(scale: scale, top: 0.78, bottom: 0.6)
        let side = image(scale: scale, top: 0.5, bottom: 0.3)
        let count = Int(Self.depth / Self.spacing)
        for index in 0...count {
            let edge = min(index, count - index)
            guard let picture = edge == 0 ? face : edge <= 2 ? bevel : side else { continue }
            let slice = CALayer()
            slice.contents = picture
            slice.contentsScale = scale
            slice.bounds = CGRect(x: 0, y: 0, width: CGFloat(picture.width) / scale, height: CGFloat(picture.height) / scale)
            slice.minificationFilter = .trilinear
            slice.zPosition = CGFloat(index) * Self.spacing - Self.depth / 2
            solid.addSublayer(slice)
        }
    }

    /// The symbol filled with a vertical gray gradient.
    private func image(scale: CGFloat, top: CGFloat, bottom: CGFloat) -> CGImage? {
        let configuration = NSImage.SymbolConfiguration(pointSize: 46, weight: .medium)
        guard let symbol = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration) else { return nil }
        // Clear margins keep the edges smooth while turning.
        let size = CGSize(width: symbol.size.width + 4, height: symbol.size.height + 4)
        guard let context = CGContext(
            data: nil,
            width: Int(size.width * scale),
            height: Int(size.height * scale),
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.scaleBy(x: scale, y: scale)
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        let bounds = NSRect(origin: .zero, size: size)
        symbol.draw(in: bounds.insetBy(dx: 2, dy: 2))
        context.setBlendMode(.sourceIn)
        NSGradient(starting: NSColor(white: bottom, alpha: 1), ending: NSColor(white: top, alpha: 1))?.draw(in: bounds, angle: 90)
        return context.makeImage()
    }

    private func animate() {
        let turn = CASpringAnimation(perceptualDuration: 1.1, bounce: 0.12)
        turn.keyPath = "transform.rotation.y"
        turn.fromValue = Self.restingAngle - .pi * 1.25
        turn.toValue = Self.restingAngle
        turn.duration = turn.settlingDuration
        turn.fillMode = .backwards

        let grow = CASpringAnimation(perceptualDuration: 0.7, bounce: 0.15)
        grow.keyPath = "transform.scale"
        grow.fromValue = 0.5
        grow.toValue = 1
        grow.duration = grow.settlingDuration

        let drift = CABasicAnimation(keyPath: "transform.rotation.y")
        drift.isAdditive = true
        drift.fromValue = 0
        drift.toValue = CGFloat.pi * 0.12
        drift.duration = 2.6
        drift.autoreverses = true
        drift.repeatCount = .infinity
        drift.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        drift.beginTime = CACurrentMediaTime() + 1.1

        solid.add(turn, forKey: "turn")
        solid.add(grow, forKey: "grow")
        solid.add(drift, forKey: "drift")
    }
}
