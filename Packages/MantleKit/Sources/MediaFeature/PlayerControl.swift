import AppKit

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

    static func event(for command: MediaCommand, bundle: String, target: NSAppleEventDescriptor) -> NSAppleEventDescriptor {
        let suite = code(bundle == "com.apple.Music" ? "hook" : "spfy")
        func make(_ suite: AEEventClass, _ id: String) -> NSAppleEventDescriptor {
            NSAppleEventDescriptor(
                eventClass: suite, eventID: code(id), targetDescriptor: target,
                returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID)
            )
        }
        switch command {
        case .play: return make(suite, "Play")
        case .toggle: return make(suite, "PlPs")
        case .next: return make(suite, "Next")
        case .previous: return make(suite, "Prev")
        case .seek(let position):
            let property = NSAppleEventDescriptor.record()
            property.setDescriptor(NSAppleEventDescriptor(typeCode: code("prop")), forKeyword: code("want"))
            property.setDescriptor(NSAppleEventDescriptor(enumCode: code("prop")), forKeyword: code("form"))
            property.setDescriptor(NSAppleEventDescriptor(typeCode: code("pPos")), forKeyword: code("seld"))
            property.setDescriptor(.null(), forKeyword: code("from"))
            let event = make(code("core"), "setd")
            event.setParam(property.coerce(toDescriptorType: code("obj ")) ?? property, forKeyword: code("----"))
            event.setParam(NSAppleEventDescriptor(double: position), forKeyword: code("data"))
            return event
        }
    }

    private static func code(_ text: String) -> FourCharCode { text.utf8.reduce(0) { $0 << 8 | FourCharCode($1) } }
}
