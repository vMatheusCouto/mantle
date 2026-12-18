import MantleDesign
import SwiftUI

/// Solid black at rest, so it disappears into the hardware notch. When open it
/// can fade into Liquid Glass, staying black along the notch itself.
struct NotchBackground: View {
    let shape: NotchShape
    let isGlass: Bool
    /// Share of the height taken by the hardware notch.
    let notchFraction: CGFloat
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let showsGlass = isGlass && !reduceTransparency && contrast == .standard
        ZStack {
            if showsGlass {
                Color.clear
                    .glassEffect(.clear, in: shape)
                    .transition(.opacity)
            }
            // Always present, so the top stays opaque while the glass fades.
            LinearGradient(stops: fade, startPoint: .top, endPoint: .bottom)
            shape.fill(.black).opacity(showsGlass ? 0 : 1)
        }
    }

    private var fade: [Gradient.Stop] {
        // Black through the top half keeps text readable on any desktop.
        let start = min(max(notchFraction, 0.5), 0.6)
        return [
            .init(color: .black, location: 0),
            .init(color: .black, location: start),
            .init(color: .black.opacity(0.7), location: start + (1 - start) * 0.3),
            .init(color: .black.opacity(0.25), location: start + (1 - start) * 0.65),
            .init(color: .black.opacity(0), location: 1),
        ]
    }
}
