import AppKit

/// Takes the volume and brightness keys before the system sees them. It asks
/// for special keys only, so nothing that is typed ever reaches it.
@MainActor
final class LevelKeyTap {
    /// Answers whether the key was handled. Others continue to the system.
    private let handle: (LevelKey, NSEvent.ModifierFlags) -> Bool
    private var port: CFMachPort?
    private var source: CFRunLoopSource?

    init(handle: @escaping (LevelKey, NSEvent.ModifierFlags) -> Bool) { self.handle = handle }

    /// CGPreflightPostEventAccess would keep its first answer until the app
    /// restarts, so it would never notice the switch being turned on.
    static var isAllowed: Bool { AXIsProcessTrusted() }
    static func requestAccess() { CGRequestPostEventAccess() }

    var isRunning: Bool { port != nil }

    func start() {
        guard port == nil, Self.isAllowed else { return }
        let callback: CGEventTapCallBack = { _, type, event, context in
            guard let context else { return Unmanaged.passUnretained(event) }
            let tap = Unmanaged<LevelKeyTap>.fromOpaque(context).takeUnretainedValue()
            // Runs on the main run loop, where the source is added.
            nonisolated(unsafe) let event = event
            let isTaken = MainActor.assumeIsolated { tap.receive(type, event) }
            return isTaken ? nil : Unmanaged.passUnretained(event)
        }
        // The tap outlives neither its owner nor stop().
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: CGEventMask(1) << CGEventMask(NSEvent.EventType.systemDefined.rawValue),
            callback: callback, userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return }
        self.port = port
        source = CFMachPortCreateRunLoopSource(nil, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    }

    func stop() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let port { CFMachPortInvalidate(port) }
        source = nil
        port = nil
    }

    private func receive(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            // Without permission it stays off, and the keys belong to the system again.
            if Self.isAllowed, let port { CGEvent.tapEnable(tap: port, enable: true) } else { stop() }
            return false
        }
        let specialKey: Int16 = 8
        guard let event = NSEvent(cgEvent: event), event.type == .systemDefined, event.subtype.rawValue == specialKey,
              let key = LevelKey(data: event.data1) else { return false }
        return handle(key, event.modifierFlags)
    }
}
