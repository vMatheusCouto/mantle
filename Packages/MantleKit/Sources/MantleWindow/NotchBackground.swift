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

    var body: some View {
        let showsGlass = isGlass && !reduceTransparency
        ZStack {
            if showsGlass {
                Color.clear
                    .glassEffect(.regular, in: shape)
                    .transition(.opacity)
                LinearGradient(stops: fade, startPoint: .top, endPoint: .bottom)
            }
            shape.fill(.black).opacity(showsGlass ? 0 : 1)
        }
    }

    private var fade: [Gradient.Stop] {
        let start = min(max(notchFraction, 0), 0.5)
        return [
            .init(color: .black, location: 0),
            .init(color: .black, location: start),
            .init(color: .black.opacity(0.82), location: start + (1 - start) * 0.35),
            .init(color: .black.opacity(0.5), location: start + (1 - start) * 0.7),
            .init(color: .black.opacity(0.25), location: 1),
        ]
    }
}
