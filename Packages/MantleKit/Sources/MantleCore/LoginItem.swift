import Observation
import ServiceManagement

/// Whether the app opens when the person logs in.
@MainActor
@Observable
public final class LoginItem {
    private var isRegistered = SMAppService.mainApp.status == .enabled
    public private(set) var error: String?

    public init() {}

    public var isOn: Bool {
        get { isRegistered }
        set {
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                error = nil
            } catch {
                self.error = error.localizedDescription
            }
            isRegistered = SMAppService.mainApp.status == .enabled
        }
    }
}
