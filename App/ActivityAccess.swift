import ActivityFeature
import Observation
import ServiceManagement

/// Turns the background relay for other apps on and off.
@MainActor
@Observable
final class ActivityAccess {
    private(set) var isOn: Bool
    private(set) var needsApproval = false
    private(set) var error: String?
    @ObservationIgnored private let module: ActivityModule
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let service = SMAppService.agent(plistName: "io.github.vmatheuscouto.Mantle.agent.plist")
    private static let key = "acceptsActivities"

    init(module: ActivityModule, defaults: UserDefaults = .standard) {
        self.module = module
        self.defaults = defaults
        isOn = defaults.bool(forKey: Self.key)
        module.usesRelay = isOn
    }

    /// For switches. Turning it off finishes in the background.
    var isRequested: Bool {
        get { isOn }
        set { Task { await set(newValue) } }
    }

    private func set(_ isOn: Bool) async {
        error = nil
        do {
            if isOn { try service.register() } else { try await service.unregister() }
        } catch {
            // Waiting for approval also throws, and is not a failure.
            if service.status != .requiresApproval { self.error = error.localizedDescription }
        }
        needsApproval = isOn && service.status == .requiresApproval
        self.isOn = isOn && self.error == nil
        defaults.set(self.isOn, forKey: Self.key)
        module.usesRelay = self.isOn
    }

    /// Approval happens in System Settings, which sends no notification.
    func refreshApproval() { needsApproval = isOn && service.status == .requiresApproval }

    func openSystemSettings() { SMAppService.openSystemSettingsLoginItems() }
}
