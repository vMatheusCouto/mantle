import SwiftUI

extension View {
    /// Highlights one of several equally wide segments. A single capsule glides
    /// between them, so it never fades on the way.
    public func selectionCapsule(index: Int?, count: Int, opacity: Double) -> some View {
        background { SelectionCapsule(index: index, count: count, opacity: opacity) }
    }
}

private struct SelectionCapsule: View {
    let index: Int?
    let count: Int
    let opacity: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width / CGFloat(max(count, 1))
            Capsule()
                .fill(.white.opacity(index == nil ? 0 : opacity))
                .frame(width: width)
                .offset(x: width * CGFloat(index ?? 0))
                // Without motion it moves at once.
                .animation(reduceMotion ? nil : Motion.selection, value: index)
        }
        .accessibilityHidden(true)
    }
}
