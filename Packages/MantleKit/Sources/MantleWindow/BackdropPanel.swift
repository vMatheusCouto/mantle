import AppKit
import CoreGraphics
import SwiftUI

/// Blurs the menu bar around the open notch, fading to clear below it.
///
/// Ends above the glass part of the panel, which needs a sharp background to
/// refract.
///
/// Sits below the notch panel and never receives events. It is ordered out
/// while the notch is closed, so it has no cost at rest.
final class BackdropPanel: NSPanel {
    static let size = CGSize(width: 760, height: 96)

    let strength: Double
    private var isShown = false

    /// - Parameter strength: From 0, barely visible, to 1.
    init(contentRect: NSRect, strength: Double = 0.5) {
        self.strength = strength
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

        if let mask = Self.fadeMask(size: contentRect.size) {
            contentView = ProgressiveBlurView(
                frame: NSRect(origin: .zero, size: contentRect.size),
                radius: 4 + 16 * strength,
                mask: mask
            )
        }
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func setShown(_ isShown: Bool, animated: Bool) {
        guard isShown != self.isShown else { return }
        self.isShown = isShown
        if isShown { orderFrontRegardless() }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = animated ? (isShown ? 0.45 : 0.3) : 0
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
        func ease(_ distance: CGFloat) -> CGFloat {
            let t = 1 - min(1, distance)
            return t * t * (3 - 2 * t)
        }
        return ease(abs(x) / (size.width / 2)) * ease(y / size.height)
    }

    fileprivate static func fadeMask(size: CGSize) -> CGImage? {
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
        return image
    }
}

/// The same blur, for a window that shows a notch of its own.
public struct NotchBackdrop: NSViewRepresentable {
    private let strength: Double

    public init(strength: Double) { self.strength = strength }

    public func makeNSView(context: Context) -> NSView {
        let frame = NSRect(origin: .zero, size: BackdropPanel.size)
        guard let mask = BackdropPanel.fadeMask(size: frame.size) else { return NSView() }
        return ProgressiveBlurView(frame: frame, radius: 4 + 16 * strength, mask: mask)
    }

    public func updateNSView(_ view: NSView, context: Context) {}

    public func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSView, context: Context) -> CGSize? { BackdropPanel.size }
}
