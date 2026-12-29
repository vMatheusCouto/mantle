import AppKit
import os

/// Controls a player that is not the current one. The system only passes
/// media commands to the current player, so this asks the app itself, which
/// works for the few that accept it. macOS asks the user the first time.
enum PlayerControl {
    static let bundles: Set<String> = ["com.apple.Music", "com.spotify.client"]

    /// Returns whether the app may be controlled.
    @concurrent static func send(_ command: MediaCommand, to bundle: String, pid: Int32) async -> Bool {
        guard bundles.contains(bundle) else { return false }
        let target = NSAppleEventDescriptor(processIdentifier: pid)
        let event = event(for: command, bundle: bundle, target: target)
        // Waits for the answer, so this never runs on the main thread.
        guard let address = target.aeDesc,
              AEDeterminePermissionToAutomateTarget(address, event.eventClass, event.eventID, true) == noErr else { return false }
        return (try? event.sendEvent(options: .noReply, timeout: 5)) != nil
    }

    /// Where the player is right now, asked from the player itself. What it
    /// tells the system is often a little off. `asks` allows macOS to ask the
    /// user, which must not happen over the lock screen.
    @concurrent static func position(of bundle: String, pid: Int32, asks: Bool = false) async -> (position: TimeInterval, date: Date)? {
        guard bundles.contains(bundle), pid > 0 else { return nil }
        let event = make(code("core"), "getd", target: NSAppleEventDescriptor(processIdentifier: pid))
        event.setParam(playerPosition, forKeyword: code("----"))
        guard let address = event.attributeDescriptor(forKeyword: code("addr"))?.aeDesc else { return nil }
        let permission = AEDeterminePermissionToAutomateTarget(address, event.eventClass, event.eventID, asks)
        guard permission == noErr else {
            logger.notice("no position from \(bundle, privacy: .public): \(permission)")
            return nil
        }
        let start = Date.now
        guard let reply = try? event.sendEvent(options: [.waitForReply, .neverInteract], timeout: 1) else { return nil }
        let travel = Date.now.timeIntervalSince(start)
        guard travel < 0.25, let value = reply.paramDescriptor(forKeyword: code("----"))?.coerce(toDescriptorType: code("doub")) else { return nil }
        return (value.doubleValue, start + travel / 2)
    }

    private static let logger = Logger(subsystem: "io.github.vmatheuscouto.Mantle", category: "sync")

    private static var playerPosition: NSAppleEventDescriptor {
        let property = NSAppleEventDescriptor.record()
        property.setDescriptor(NSAppleEventDescriptor(typeCode: code("prop")), forKeyword: code("want"))
        property.setDescriptor(NSAppleEventDescriptor(enumCode: code("prop")), forKeyword: code("form"))
        property.setDescriptor(NSAppleEventDescriptor(typeCode: code("pPos")), forKeyword: code("seld"))
        property.setDescriptor(.null(), forKeyword: code("from"))
        return property.coerce(toDescriptorType: code("obj ")) ?? property
    }

    private static func make(_ suite: AEEventClass, _ id: String, target: NSAppleEventDescriptor) -> NSAppleEventDescriptor {
        NSAppleEventDescriptor(
            eventClass: suite, eventID: code(id), targetDescriptor: target,
            returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID)
        )
    }

    static func event(for command: MediaCommand, bundle: String, target: NSAppleEventDescriptor) -> NSAppleEventDescriptor {
        let suite = code(bundle == "com.apple.Music" ? "hook" : "spfy")
        func make(_ suite: AEEventClass, _ id: String) -> NSAppleEventDescriptor { Self.make(suite, id, target: target) }
        switch command {
        case .play: return make(suite, "Play")
        case .toggle: return make(suite, "PlPs")
        case .next: return make(suite, "Next")
        case .previous: return make(suite, "Prev")
        case .seek(let position):
            let event = make(code("core"), "setd")
            event.setParam(playerPosition, forKeyword: code("----"))
            event.setParam(NSAppleEventDescriptor(double: position), forKeyword: code("data"))
            return event
        }
    }

    private static func code(_ text: String) -> FourCharCode { text.utf8.reduce(0) { $0 << 8 | FourCharCode($1) } }
}
