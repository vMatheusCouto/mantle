import AppKit
import MantleCore

/// Invisible panel that receives the keyboard while the notch is used with it.
///
/// The notch itself never becomes key. This panel does, without activating
/// Mantle, and ordering it out hands the keyboard back to the app in front.
final class KeyboardPanel: NSPanel {
    var onKey: (NotchKey) -> Void = { _ in }
    var onCancel: () -> Void = {}

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 1, height: 1), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isFloatingPanel = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        level = .mainMenu + 3
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        isReleasedWhenClosed = false
        animationBehavior = .none
        setAccessibilityElement(false)
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// The keyboard went elsewhere, for example to a window that was clicked.
    override func resignKey() {
        super.resignKey()
        if isVisible { onCancel() }
    }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 126: onKey(.up)
        case 125: onKey(.down)
        case 123: onKey(.left)
        case 124: onKey(.right)
        case 36, 76: onKey(.confirm)
        case 51, 117: onKey(.delete)
        case 53: onCancel()
        default:
            guard event.modifierFlags.isDisjoint(with: [.command, .control]), let text = event.characters,
                  !text.isEmpty, text.unicodeScalars.allSatisfy({ !$0.properties.isDefaultIgnorableCodePoint && $0.value >= 32 && $0.value < 0xF700 })
            else { return }
            onKey(.text(text))
        }
    }
}
