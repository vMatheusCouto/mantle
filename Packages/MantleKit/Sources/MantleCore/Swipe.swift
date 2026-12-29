import CoreGraphics

/// Where two fingers moved on the trackpad.
public enum Swipe: Sendable, Equatable {
    case left, right, up, down
}

/// A module that answers a sideways swipe on the notch.
@MainActor
public protocol SwipeNavigable: AnyObject {
    /// Returns whether there was something to move to.
    func swipe(forward: Bool) -> Bool
    /// Follows the fingers over the open panel. Returns whether letting go now
    /// began to change something.
    func drag(to offset: CGFloat) -> Bool
    /// The fingers left. Returns whether something changed without a sign before.
    func endDrag(velocity: CGFloat) -> Bool
}

/// Recognizes one swipe for each time the fingers touch the trackpad.
public struct SwipeTracker: Sendable {
    static let sideways: CGFloat = 40
    static let vertical: CGFloat = 26

    /// Movement so far, in the direction of the fingers.
    public private(set) var total = CGSize.zero
    /// The open notch follows a sideways movement from here on.
    public private(set) var isSideways = false
    private var isDone = false
    private var velocity: CGFloat = 0
    private var lastTime: Double?

    public init() {}

    /// Over the open notch, where only the end of a sideways movement counts.
    public mutating func follow(_ delta: CGSize, at time: Double) -> Swipe? {
        guard !isDone else { return nil }
        total.width += delta.width
        total.height += delta.height
        if let lastTime, time > lastTime {
            velocity = velocity * 0.4 + delta.width / max(time - lastTime, 0.004) * 0.6
        }
        lastTime = time
        let x = abs(total.width), y = abs(total.height)
        if !isSideways, x > 6, x > y * 1.5 { isSideways = true }
        guard !isSideways, y > Self.vertical, y > x * 1.5 else { return nil }
        isDone = true
        return total.height < 0 ? .up : .down
    }

    /// In points per second. None if the fingers rested before they left.
    public func velocity(at time: Double) -> CGFloat { time - (lastTime ?? 0) < 0.09 ? velocity : 0 }

    public mutating func move(by delta: CGSize) -> Swipe? {
        guard !isDone else { return nil }
        total.width += delta.width
        total.height += delta.height
        let x = abs(total.width), y = abs(total.height)
        // A diagonal movement could mean either, so it waits.
        let swipe: Swipe? = if x > Self.sideways, x > y * 1.5 {
            total.width < 0 ? .left : .right
        } else if y > Self.vertical, y > x * 1.5 {
            total.height < 0 ? .up : .down
        } else { nil }
        isDone = swipe != nil
        return swipe
    }

    /// How far the notch gives way to the fingers, less and less the further
    /// they go.
    public var pull: CGSize {
        guard !isDone else { return .zero }
        func soften(_ value: CGFloat, limit: CGFloat) -> CGFloat { value / (abs(value) + 40) * limit }
        return CGSize(width: soften(total.width, limit: 14), height: soften(max(total.height, 0), limit: 16))
    }
}
