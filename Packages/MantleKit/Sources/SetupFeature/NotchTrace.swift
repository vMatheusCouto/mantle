import MantleCore
import SwiftUI

/// Two points of light that run in along the top of the display, follow the
/// notch around and meet below it.
struct NotchTrace: View, Animatable {
    let notch: CGSize
    /// From 0, at the edges of the display, to 1, where they meet.
    var progress: CGFloat
    /// Fades the line once the light of the notch takes over.
    let isOver: Bool

    // Both ends of the line follow from it, so it has to animate as one.
    nonisolated var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        ZStack {
            half
            half.scaleEffect(x: -1)
        }
        .opacity(isOver ? 0 : 1)
        .animation(.smooth(duration: 1.2), value: isOver)
        .blendMode(.plusLighter)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var half: some View {
        ZStack {
            line(length: 0.3, width: 5, opacity: 0.35).blur(radius: 7)
            line(length: 0.3, width: 1.5, opacity: 0.45)
            // The head is the brightest.
            line(length: 0.08, width: 2, opacity: 1)
        }
        // Blurs only what is near the notch’s height, not the whole display.
        .frame(height: notch.height + 40, alignment: .top)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func line(length: CGFloat, width: CGFloat, opacity: Double) -> some View {
        // The tail stops where the notch begins, so its outline stays lit.
        NotchHalfOutline(notch: notch)
            .trim(from: min(max(progress * (1 + length) - length, 0), 0.84), to: min(progress * (1 + length), 1))
            .stroke(.white.opacity(opacity), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }
}

/// From the left edge of the display to the bottom center of the notch.
private struct NotchHalfOutline: Shape {
    let notch: CGSize

    func path(in rect: CGRect) -> Path {
        // The corners of the notch at rest.
        let top: CGFloat = 6, bottom: CGFloat = 12
        let side = rect.midX - notch.width / 2
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: side - top, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: side, y: rect.minY + top), control: CGPoint(x: side, y: rect.minY))
        path.addLine(to: CGPoint(x: side, y: rect.minY + notch.height - bottom))
        path.addQuadCurve(to: CGPoint(x: side + bottom, y: rect.minY + notch.height), control: CGPoint(x: side, y: rect.minY + notch.height))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.minY + notch.height))
        return path
    }
}
