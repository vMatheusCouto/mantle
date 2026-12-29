/// Keys a module can answer while the notch is open from the keyboard.
public enum NotchKey: Sendable, Equatable {
    case up, down, left, right, confirm, delete
    case text(String)
}

/// A module that can be used without the pointer.
@MainActor
public protocol KeyboardNavigable: AnyObject {
    /// Called as the keyboard starts and stops controlling the module.
    func setKeyboardActive(_ isActive: Bool)
    /// Returns whether the notch should close, because the user is done.
    func handle(_ key: NotchKey) -> Bool
}
