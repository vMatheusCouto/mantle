import CoreGraphics
import MantleCore
import MantleDesign
import SwiftUI

/// Light that spills out of the notch, in the colors of what it shows.
struct StageLight: View {
    let colors: [Color]
    let model: NotchModel
    let isLit: Bool
    @State private var drifts = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack(alignment: .top) {
                beam(colors[0], opacity: 0.6, width: size.width * 1.1, height: size.height * 1.15)
                beam(colors[1], opacity: 0.55, width: size.width * 0.9, height: size.height * 0.95)
                    .offset(x: size.width * (drifts ? -0.2 : -0.06))
                beam(colors[2], opacity: 0.55, width: size.width * 0.9, height: size.height * 0.9)
                    .offset(x: size.width * (drifts ? 0.08 : 0.22))
                rim
            }
            .frame(width: size.width, height: size.height, alignment: .top)
            // Grows out of the notch.
            .scaleEffect(x: isLit || reduceMotion ? 1 : 0.2, y: isLit || reduceMotion ? 1 : 0.05, anchor: .top)
            .opacity(isLit ? 1 : 0)
        }
        // Dark gradients would otherwise show as steps.
        .overlay { Image(decorative: Self.grain, scale: 2).resizable(resizingMode: .tile).opacity(isLit ? 0.035 : 0).blendMode(.plusLighter) }
        .animation(.smooth(duration: 1.4), value: colors)
        .animation(reduceMotion ? .easeOut(duration: 0.3) : .smooth(duration: 2), value: isLit)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 9).repeatForever(autoreverses: true)) { drifts = true }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func beam(_ color: Color, opacity: Double, width: CGFloat, height: CGFloat) -> some View {
        EllipticalGradient(
            stops: [
                .init(color: color.opacity(opacity), location: 0),
                .init(color: color.opacity(opacity * 0.45), location: 0.3),
                .init(color: color.opacity(opacity * 0.12), location: 0.65),
                .init(color: color.opacity(0), location: 1),
            ],
            center: .center
        )
        .frame(width: width, height: height * 2)
        .offset(y: -height)
        .frame(height: height, alignment: .top)
        .blendMode(.plusLighter)
    }

    /// Follows the shape of the notch as it grows.
    private var rim: some View {
        let size = model.bodySize, isClosing = model.presentation == .idle || model.presentation == .compact
        return ZStack {
            ForEach([(blur: 36.0, spread: 24.0, opacity: 0.45), (blur: 6.0, spread: 3.0, opacity: 0.6)], id: \.blur) { layer in
                UnevenRoundedRectangle(bottomLeadingRadius: 30, bottomTrailingRadius: 30, style: .continuous)
                    .fill(LinearGradient(colors: [colors[1], colors[0], colors[2]], startPoint: .leading, endPoint: .trailing))
                    .frame(width: size.width + layer.spread, height: size.height + layer.spread / 2)
                    .blur(radius: layer.blur)
                    .opacity(layer.opacity)
            }
        }
        .frame(height: size.height, alignment: .top)
        .animation(Motion.resolved(isClosing ? Motion.collapse : Motion.expandHeight, reduceMotion: reduceMotion), value: size)
        .blendMode(.plusLighter)
    }

    private static let grain: CGImage = {
        let side = 128
        var random = SystemRandomNumberGenerator()
        let pixels = (0..<side * side).map { _ in UInt8.random(in: 0...255, using: &random) }
        return CGImage(
            width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: side,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
            provider: CGDataProvider(data: Data(pixels) as CFData)!, decode: nil, shouldInterpolate: false, intent: .defaultIntent
        )!
    }()
}
