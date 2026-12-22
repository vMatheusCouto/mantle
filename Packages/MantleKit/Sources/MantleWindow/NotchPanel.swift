import AppKit

/// Borderless, non-activating panel that hosts the notch on one display.
///
/// It never becomes key, so the frontmost app keeps focus.
public final class NotchPanel: NSPanel {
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

    /// Takes the panel off the screen. Never set `ignoresMouseEvents` for this:
    /// once set, even to false, the clear parts take the clicks meant for the
    /// menu bar.
    var isAway = true {
        didSet { if isAway { orderOut(nil) } else { orderFrontRegardless() } }
    }

    // Liquid Glass is drawn flat in windows AppKit considers inactive, and this
    // panel never becomes active so it cannot take focus. There is no public
    // way to ask for the active look. If AppKit stops calling these, the glass
    // goes flat and nothing else changes.
    @objc(_hasActiveAppearance) private func drawsAsActive() -> Bool { true }
    @objc(_hasKeyAppearance) private func drawsAsKey() -> Bool { true }

    public override var canBecomeKey: Bool { false }
    public override var canBecomeMain: Bool { false }
}
