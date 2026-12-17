import CoreGraphics

/// Resolves the hardware notch rectangle for a display.
///
/// Pure value type so it can be computed and tested off the main actor.
public struct NotchGeometry: Sendable, Equatable {
    public let notchRect: CGRect
    public let hasHardwareNotch: Bool

    /// - Parameters:
    ///   - screenFrame: The display frame in global coordinates.
    ///   - safeAreaTop: `NSScreen.safeAreaInsets.top`.
    ///   - auxiliaryLeftWidth: Width of `NSScreen.auxiliaryTopLeftArea`, if any.
    ///   - auxiliaryRightWidth: Width of `NSScreen.auxiliaryTopRightArea`, if any.
    ///   - menuBarHeight: Height used when the display has no notch.
    ///   - fallbackWidth: Width of the virtual notch on displays without one.
    public init(
        screenFrame: CGRect,
        safeAreaTop: CGFloat,
        auxiliaryLeftWidth: CGFloat?,
        auxiliaryRightWidth: CGFloat?,
        menuBarHeight: CGFloat,
        fallbackWidth: CGFloat = 200
    ) {
        if safeAreaTop > 0, let left = auxiliaryLeftWidth, let right = auxiliaryRightWidth {
            let width = screenFrame.width - left - right
            notchRect = CGRect(
                x: screenFrame.minX + left,
                y: screenFrame.maxY - safeAreaTop,
                width: width,
                height: safeAreaTop
            )
            hasHardwareNotch = true
        } else {
            notchRect = CGRect(
                x: screenFrame.midX - fallbackWidth / 2,
                y: screenFrame.maxY - menuBarHeight,
                width: fallbackWidth,
                height: menuBarHeight
            )
            hasHardwareNotch = false
        }
    }
}
