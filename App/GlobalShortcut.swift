import AppKit
import Carbon.HIToolbox

/// Keyboard shortcuts that work from any app.
enum NotchShortcut: String, Identifiable {
    case none, controlOptionSpace, controlOptionN, controlOptionM
    case optionV, controlOptionV

    static let opensNotch: [Self] = [.none, .controlOptionSpace, .controlOptionN, .controlOptionM]
    static let opensClipboard: [Self] = [.none, .optionV, .controlOptionV]

    var id: Self { self }

    var symbols: String? {
        switch self {
        case .none: nil
        case .controlOptionSpace: "⌃⌥Space"
        case .controlOptionN: "⌃⌥N"
        case .controlOptionM: "⌃⌥M"
        case .optionV: "⌥V"
        case .controlOptionV: "⌃⌥V"
        }
    }

    fileprivate var keyCode: Int? {
        switch self {
        case .none: nil
        case .controlOptionSpace: kVK_Space
        case .controlOptionN: kVK_ANSI_N
        case .controlOptionM: kVK_ANSI_M
        case .optionV, .controlOptionV: kVK_ANSI_V
        }
    }

    fileprivate var modifiers: Int { self == .optionV ? optionKey : controlKey | optionKey }
}

/// Registers one shortcut with the system. Unlike watching key presses, this
/// needs no permission and never sees anything else that is typed.
@MainActor
final class GlobalShortcut {
    private let id: UInt32
    private let action: () -> Void
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?

    /// - Parameter id: Unique within the app.
    init(id: UInt32, action: @escaping () -> Void) {
        self.id = id
        self.action = action
    }

    func register(_ shortcut: NotchShortcut) {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        hotKey = nil
        guard let keyCode = shortcut.keyCode else { return }
        installHandler()
        let id = EventHotKeyID(signature: 0x4D4E_544C, id: id)
        RegisterEventHotKey(UInt32(keyCode), UInt32(shortcut.modifiers), id, GetEventDispatcherTarget(), 0, &hotKey)
    }

    private func installHandler() {
        guard handler == nil else { return }
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        // The app delegate keeps this object for as long as the app runs.
        let context = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetEventDispatcherTarget(), { _, event, context in
            guard let context else { return OSStatus(eventNotHandledErr) }
            var pressed = EventHotKeyID()
            GetEventParameter(
                event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                nil, MemoryLayout<EventHotKeyID>.size, nil, &pressed
            )
            let id = pressed.id
            let shortcut = Unmanaged<GlobalShortcut>.fromOpaque(context).takeUnretainedValue()
            return MainActor.assumeIsolated {
                // Every shortcut hears about all of them.
                guard shortcut.id == id else { return OSStatus(eventNotHandledErr) }
                shortcut.action()
                return noErr
            }
        }, 1, &event, context, &handler)
    }
}
