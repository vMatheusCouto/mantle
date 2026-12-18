import AppKit

/// Borderless, non-activating panel that hosts the notch on one display.
///
/// It never becomes key unless a module explicitly needs keyboard input, so
/// the frontmost app keeps focus.
public final class NotchPanel: NSPanel {
    public var acceptsKeyboardInput = false

    public init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovable = false
        level = .mainMenu + 3
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        isReleasedWhenClosed = false
        animationBehavior = .none
        appearance = NSAppearance(named: .darkAqua)
    }

    public override var canBecomeKey: Bool { acceptsKeyboardInput }
    public override var canBecomeMain: Bool { false }
}
