import AppKit
import Carbon.HIToolbox

/// Keyboard shortcuts that open and close the notch from any app.
enum NotchShortcut: String, CaseIterable, Identifiable {
    case none, controlOptionSpace, controlOptionN, controlOptionM

    var id: Self { self }

    var symbols: String? {
        switch self {
        case .none: nil
        case .controlOptionSpace: "⌃⌥Space"
        case .controlOptionN: "⌃⌥N"
        case .controlOptionM: "⌃⌥M"
        }
    }

    fileprivate var keyCode: Int? {
        switch self {
        case .none: nil
        case .controlOptionSpace: kVK_Space
        case .controlOptionN: kVK_ANSI_N
        case .controlOptionM: kVK_ANSI_M
        }
    }
}

/// Registers one shortcut with the system. Unlike watching key presses, this
/// needs no permission and never sees anything else that is typed.
@MainActor
final class GlobalShortcut {
    private let action: () -> Void
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?

    init(action: @escaping () -> Void) { self.action = action }

    func register(_ shortcut: NotchShortcut) {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        hotKey = nil
        guard let keyCode = shortcut.keyCode else { return }
        installHandler()
        let id = EventHotKeyID(signature: 0x4D4E_544C, id: 1)
        RegisterEventHotKey(UInt32(keyCode), UInt32(controlKey | optionKey), id, GetEventDispatcherTarget(), 0, &hotKey)
    }

    private func installHandler() {
        guard handler == nil else { return }
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        // The app delegate keeps this object for as long as the app runs.
        let context = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetEventDispatcherTarget(), { _, _, context in
            guard let context else { return OSStatus(eventNotHandledErr) }
            let shortcut = Unmanaged<GlobalShortcut>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { shortcut.action() }
            return noErr
        }, 1, &event, context, &handler)
    }
}
