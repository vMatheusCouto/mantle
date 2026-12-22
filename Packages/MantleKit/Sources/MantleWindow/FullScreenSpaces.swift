import AppKit

/// Asks the window server which displays show a full-screen app. There is no
/// public way to for other apps, so the functions are looked up and may be
/// missing. The notch then stays visible.
enum FullScreenSpaces {
    private typealias Connection = @convention(c) () -> Int32
    private typealias ManagedSpaces = @convention(c) (Int32) -> Unmanaged<CFArray>?

    private static let functions: (Connection, ManagedSpaces)? = {
        guard let library = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY),
              let connection = dlsym(library, "CGSMainConnectionID"),
              let spaces = dlsym(library, "CGSCopyManagedDisplaySpaces") else { return nil }
        return (unsafeBitCast(connection, to: Connection.self), unsafeBitCast(spaces, to: ManagedSpaces.self))
    }()

    @MainActor static func displays() -> Set<CGDirectDisplayID> {
        guard let (connection, spaces) = functions,
              let list = spaces(connection())?.takeRetainedValue() as? [[String: Any]] else { return [] }
        let names = identifiers(in: list)
        guard !names.isEmpty else { return [] }
        let ids = NSScreen.screens.compactMap(\.displayID)
        // One entry stands for every display when they share their spaces.
        if names.contains("Main"), list.count == 1 { return Set(ids) }
        return Set(ids.filter { id in
            guard let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else { return false }
            return names.contains(CFUUIDCreateString(nil, uuid) as String)
        })
    }

    /// Displays whose current space belongs to a full-screen app.
    static func identifiers(in list: [[String: Any]]) -> Set<String> {
        Set(list.compactMap { display in
            guard (display["Current Space"] as? [String: Any])?["type"] as? Int == 4 else { return nil }
            return display["Display Identifier"] as? String
        })
    }
}
