import SwiftUI

/// The notch silhouette: flared top corners that blend into the menu bar and
/// rounded bottom corners. Both radii animate.
public struct NotchShape: Shape {
    public var topRadius: CGFloat
    public var bottomRadius: CGFloat

    public init(topRadius: CGFloat = 6, bottomRadius: CGFloat = 14) {
        self.topRadius = topRadius
        self.bottomRadius = bottomRadius
    }

    public var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(topRadius, bottomRadius) }
        set {
            topRadius = newValue.first
            bottomRadius = newValue.second
        }
    }

    public func path(in rect: CGRect) -> Path {
        let top = min(topRadius, rect.width / 4)
        let body = rect.insetBy(dx: top, dy: 0)
        let bottom = min(bottomRadius, body.height / 2, body.width / 2)
        // Continuous corners, the curve the system uses for its own surfaces.
        var path = UnevenRoundedRectangle(
            bottomLeadingRadius: bottom,
            bottomTrailingRadius: bottom,
            style: .continuous
        ).path(in: body)

        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: body.minX, y: rect.minY + top),
            control: CGPoint(x: body.minX, y: rect.minY)
        )
        path.addLine(to: CGPoint(x: body.minX, y: rect.minY))
        path.closeSubpath()

        path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: body.maxX, y: rect.minY + top),
            control: CGPoint(x: body.maxX, y: rect.minY)
        )
        path.addLine(to: CGPoint(x: body.maxX, y: rect.minY))
        path.closeSubpath()
        return path
    }
}
