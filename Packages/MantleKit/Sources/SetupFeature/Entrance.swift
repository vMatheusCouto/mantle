import SwiftUI

extension View {
    /// Rises into focus after the parts before it.
    /// - Parameter isGlass: Only fades and rises, since blurring glass takes longer than a frame.
    func entrance(_ order: Int, isGlass: Bool = false) -> some View { modifier(Entrance(order: order, isGlass: isGlass)) }
}

private struct Entrance: ViewModifier {
    let order: Int
    let isGlass: Bool
    @State private var isIn = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .blur(radius: isIn || isGlass || reduceMotion ? 0 : 14)
            .offset(y: isIn || reduceMotion ? 0 : 22)
            .opacity(isIn ? 1 : 0)
            .onAppear {
                withAnimation(.smooth(duration: reduceMotion ? 0.3 : 0.9).delay(0.2 + Double(order) * 0.12)) { isIn = true }
            }
    }
}
