import AppKit
import QuartzCore

/// Blurs what is behind the window, with a radius that follows a mask.
///
/// No public API varies the radius, so this replaces the filter inside the
/// system's own backdrop layer. If that layer or filter ever goes missing, the
/// view fades a standard material with the same mask instead.
final class ProgressiveBlurView: NSView {
    private let effect: EffectView

    var isProgressive: Bool { effect.isProgressive }

    init(frame: NSRect, radius: CGFloat, mask: CGImage) {
        effect = EffectView(frame: NSRect(origin: .zero, size: frame.size), radius: radius, mask: mask)
        super.init(frame: frame)
        wantsLayer = true
        effect.autoresizingMask = [.width, .height]
        effect.onUpdate = { [weak self] in self?.updateFallback(mask: mask) }
        addSubview(effect)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    private func updateFallback(mask: CGImage) {
        guard !effect.isProgressive else {
            layer?.mask = nil
            return
        }
        let fade = CALayer()
        fade.frame = bounds
        fade.contents = mask
        layer?.mask = fade
    }
}

private final class EffectView: NSVisualEffectView {
    private let radius: CGFloat
    private let mask: CGImage
    private(set) var isProgressive = false
    var onUpdate: (() -> Void)?

    init(frame: NSRect, radius: CGFloat, mask: CGImage) {
        self.radius = radius
        self.mask = mask
        super.init(frame: frame)
        material = .fullScreenUI
        blendingMode = .behindWindow
        state = .active
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    // AppKit rebuilds its layers here, for example when the appearance changes.
    override func updateLayer() {
        super.updateLayer()
        isProgressive = applyVariableBlur()
        onUpdate?()
    }

    private func applyVariableBlur() -> Bool {
        let make = NSSelectorFromString("filterWithType:")
        guard let backdrop = layer.flatMap(Self.backdrop(in:)),
              backdrop.responds(to: NSSelectorFromString("setScale:")),
              let type = NSClassFromString("CAFilter") as? NSObject.Type,
              type.responds(to: make),
              let filter = type.perform(make, with: "variableBlur")?.takeUnretainedValue() as? NSObject
        else { return false }
        filter.setValue(radius, forKey: "inputRadius")
        filter.setValue(mask, forKey: "inputMaskImage")
        filter.setValue(true, forKey: "inputNormalizeEdges")
        backdrop.filters = [filter]
        // Sampled at low resolution by default, which shows where the blur ends.
        backdrop.setValue(1, forKey: "scale")
        // The remaining layers tint the material gray.
        backdrop.superlayer?.sublayers?.forEach { $0.isHidden = $0 !== backdrop }
        return true
    }

    private static func backdrop(in layer: CALayer) -> CALayer? {
        if NSStringFromClass(type(of: layer)) == "CABackdropLayer" { return layer }
        return layer.sublayers?.lazy.compactMap(backdrop(in:)).first
    }
}
