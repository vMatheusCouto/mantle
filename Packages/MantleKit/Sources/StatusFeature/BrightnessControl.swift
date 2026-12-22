import AppKit

/// Reads, changes and follows the brightness of displays. There is no public
/// way to, so the functions are looked up and may be missing.
@MainActor
final class BrightnessControl {
    private typealias Get = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias Set = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private typealias CanChange = @convention(c) (CGDirectDisplayID) -> Bool
    private typealias Register = @convention(c) (CGDirectDisplayID, CGDirectDisplayID, CFNotificationCallback) -> Int32
    private typealias Unregister = @convention(c) (CGDirectDisplayID, CGDirectDisplayID) -> Int32

    private struct Functions {
        let get: Get
        let set: Set
        let canChange: CanChange
        let register: Register
        let unregister: Unregister

        init?() {
            guard let library = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY),
                  let get = dlsym(library, "DisplayServicesGetBrightness"),
                  let set = dlsym(library, "DisplayServicesSetBrightness"),
                  let canChange = dlsym(library, "DisplayServicesCanChangeBrightness"),
                  let register = dlsym(library, "DisplayServicesRegisterForBrightnessChangeNotifications"),
                  let unregister = dlsym(library, "DisplayServicesUnregisterForBrightnessChangeNotifications")
            else { return nil }
            self.get = unsafeBitCast(get, to: Get.self)
            self.set = unsafeBitCast(set, to: Set.self)
            self.canChange = unsafeBitCast(canChange, to: CanChange.self)
            self.register = unsafeBitCast(register, to: Register.self)
            self.unregister = unsafeBitCast(unregister, to: Unregister.self)
        }
    }

    /// Automatic brightness drifts in smaller steps than any key press.
    nonisolated static let smallestStep = 0.012

    /// The system's callback carries no context.
    private static weak var active: BrightnessControl?
    private lazy var functions = Functions()
    private var last: [CGDirectDisplayID: Double] = [:]
    private var onChange: (@MainActor (Level) -> Void)?
    private var observer: NSObjectProtocol?

    func start(onChange: @escaping @MainActor (Level) -> Void) {
        guard self.onChange == nil, functions != nil else { return }
        self.onChange = onChange
        Self.active = self
        observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.followDisplays() }
        }
        followDisplays()
    }

    func stop() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        for display in last.keys { _ = functions?.unregister(display, display) }
        last = [:]
        onChange = nil
    }

    func current(of display: CGDirectDisplayID) -> Double? {
        guard let functions, functions.canChange(display) else { return nil }
        var value: Float = 0
        return functions.get(display, &value) == 0 ? Double(value) : nil
    }

    func set(_ value: Double, of display: CGDirectDisplayID) -> Bool {
        guard let functions, functions.set(display, Float(value)) == 0 else { return false }
        last[display] = value
        return true
    }

    private func followDisplays() {
        let displays = NSScreen.screens.compactMap(\.levelDisplayID)
        for display in last.keys where !displays.contains(display) {
            _ = functions?.unregister(display, display)
            last[display] = nil
        }
        for display in displays where last[display] == nil {
            guard let value = current(of: display) else { continue }
            last[display] = value
            _ = functions?.register(display, display) { _, _, _, _, _ in
                DispatchQueue.main.async { MainActor.assumeIsolated { BrightnessControl.active?.changed() } }
            }
        }
    }

    private func changed() {
        for (display, old) in last {
            guard let new = current(of: display), new != old else { continue }
            last[display] = new
            if abs(new - old) >= Self.smallestStep { onChange?(Level(kind: .brightness, value: new)) }
        }
    }
}

extension NSScreen {
    var levelDisplayID: CGDirectDisplayID? {
        deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }

    static var pointed: NSScreen? { screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } }
}
