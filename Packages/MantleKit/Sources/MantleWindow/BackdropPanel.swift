import AppKit
import CoreGraphics

/// Blurs the desktop around the open notch, fading to clear with distance.
///
/// Sits below the notch panel and never receives events. It is ordered out
/// while the notch is closed, so it has no cost at rest.
final class BackdropPanel: NSPanel {
    static let size = CGSize(width: 1100, height: 440)

    private var isShown = false

    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        isFloatingPanel = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        level = .mainMenu + 2
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        isReleasedWhenClosed = false
        animationBehavior = .none
        alphaValue = 0

        let effect = NSVisualEffectView(frame: NSRect(origin: .zero, size: contentRect.size))
        effect.material = .fullScreenUI
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.maskImage = Self.fadeMask(size: contentRect.size)
        contentView = effect
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func setShown(_ isShown: Bool, animated: Bool) {
        guard isShown != self.isShown else { return }
        self.isShown = isShown
        if isShown { orderFrontRegardless() }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = animated ? (isShown ? 0.35 : 0.25) : 0
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            animator().alphaValue = isShown ? 1 : 0
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                // The notch may have opened again while fading out.
                guard let self, !self.isShown else { return }
                self.orderOut(nil)
            }
        }
    }

    /// Opacity at a point, with the origin at the top center.
    static func fade(x: CGFloat, y: CGFloat, size: CGSize) -> CGFloat {
        let dx = x / (size.width / 2)
        let dy = y / size.height
        let distance = min(1, (dx * dx + dy * dy).squareRoot())
        let t = 1 - distance
        return t * t * (3 - 2 * t)
    }

    private static func fadeMask(size: CGSize) -> NSImage? {
        // The fade is smooth, so a quarter-resolution mask scales up cleanly.
        let width = Int(size.width / 4), height = Int(size.height / 4)
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        for row in 0..<height {
            for column in 0..<width {
                let alpha = fade(
                    x: (CGFloat(column) + 0.5) * 4 - size.width / 2,
                    y: (CGFloat(row) + 0.5) * 4,
                    size: size
                )
                pixels[(row * width + column) * 4 + 3] = UInt8((alpha * 255).rounded())
            }
        }
        guard let provider = CGDataProvider(data: Data(pixels) as CFData),
              let image = CGImage(
                  width: width,
                  height: height,
                  bitsPerComponent: 8,
                  bitsPerPixel: 32,
                  bytesPerRow: width * 4,
                  space: CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                  provider: provider,
                  decode: nil,
                  shouldInterpolate: true,
                  intent: .defaultIntent
              ) else { return nil }
        return NSImage(cgImage: image, size: size)
    }
}
