import AppKit

/// Shows windows over the lock screen. macOS has no public way to do it, so
/// this finds the functions when needed and does nothing if they are gone.
@MainActor
final class LockScreenSpace {
    private typealias Connection = @convention(c) () -> Int32
    private typealias Create = @convention(c) (Int32, Int32, Int32) -> Int32
    private typealias SetLevel = @convention(c) (Int32, Int32, Int32) -> Int32
    private typealias Show = @convention(c) (Int32, CFArray) -> Void
    private typealias Add = @convention(c) (Int32, Int32, CFArray, Int32) -> Void

    private let connection: Int32
    private let create: Create
    private let setLevel: SetLevel
    private let show: Show
    private let add: Add
    private var spaces: [Int32: Int32] = [:]

    init?() {
        guard let library = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_NOW),
              let connection = dlsym(library, "SLSMainConnectionID"), let create = dlsym(library, "SLSSpaceCreate"),
              let setLevel = dlsym(library, "SLSSpaceSetAbsoluteLevel"), let show = dlsym(library, "SLSShowSpaces"),
              let add = dlsym(library, "SLSSpaceAddWindowsAndRemoveFromSpaces") else { return nil }
        self.connection = unsafeBitCast(connection, to: Connection.self)()
        self.create = unsafeBitCast(create, to: Create.self)
        self.setLevel = unsafeBitCast(setLevel, to: SetLevel.self)
        self.show = unsafeBitCast(show, to: Show.self)
        self.add = unsafeBitCast(add, to: Add.self)
    }

    /// - Parameter level: The lock screen itself is at 300.
    func place(_ window: NSWindow, at level: Int32) -> Bool {
        let space: Int32
        if let existing = spaces[level] {
            space = existing
        } else {
            space = create(connection, 1, 0)
            guard space != 0, setLevel(connection, space, level) == 0 else { return false }
            spaces[level] = space
        }
        show(connection, [space] as CFArray)
        window.orderFrontRegardless()
        add(connection, space, [window.windowNumber] as CFArray, 7)
        return true
    }
}
