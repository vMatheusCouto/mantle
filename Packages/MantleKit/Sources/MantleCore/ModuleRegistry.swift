import Observation
import SwiftUI

/// Owns the installed modules and decides which one fills the compact notch.
@MainActor
@Observable
public final class ModuleRegistry {
    public let modules: [any NotchModule]
    private let settings: MantleSettings
    private var selection: String?
    @ObservationIgnored private var runningIDs: Set<String> = []
    @ObservationIgnored private var isStarted = false

    public init(modules: [any NotchModule], settings: MantleSettings) {
        self.modules = modules
        self.settings = settings
    }

    public var enabledModules: [any NotchModule] {
        modules.filter { !settings.disabledModuleIDs.contains($0.id) }
    }

    /// Highest priority wins; ties go to the module registered first.
    public var activeModule: (any NotchModule)? {
        var best: (module: any NotchModule, priority: ActivityPriority)?
        for module in enabledModules {
            guard let priority = module.compactPriority else { continue }
            if let current = best, current.priority >= priority { continue }
            best = (module, priority)
        }
        return best?.module
    }

    /// The tab shown in the expanded panel. Follows the active module until
    /// the user picks another one.
    public var selectedModule: (any NotchModule)? {
        let enabled = enabledModules
        return enabled.first { $0.id == selection } ?? activeModule ?? enabled.first
    }

    public func select(_ id: String?) { selection = id }

    public func setEnabled(_ isEnabled: Bool, id: String) {
        if isEnabled {
            settings.disabledModuleIDs.remove(id)
        } else {
            settings.disabledModuleIDs.insert(id)
        }
        if isStarted { syncRunningModules() }
    }

    public func start() {
        isStarted = true
        syncRunningModules()
    }

    public func stop() {
        isStarted = false
        for module in modules where runningIDs.contains(module.id) { module.stop() }
        runningIDs.removeAll()
    }

    /// Disabled modules are stopped, so they cost nothing.
    private func syncRunningModules() {
        let enabled = Set(enabledModules.map(\.id))
        for module in modules {
            if enabled.contains(module.id), runningIDs.insert(module.id).inserted {
                module.start()
            } else if !enabled.contains(module.id), runningIDs.remove(module.id) != nil {
                module.stop()
            }
        }
    }
}

extension NotchModule {
    public var anyCompactLeading: AnyView { AnyView(compactLeading) }
    public var anyCompactTrailing: AnyView { AnyView(compactTrailing) }
    public var anyExpanded: AnyView { AnyView(expanded) }
}
