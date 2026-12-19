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

    /// Every module in the user's order. Modules they never moved come last.
    public var orderedModules: [any NotchModule] {
        let order = settings.moduleOrder
        guard !order.isEmpty else { return modules }
        let ranked = modules.enumerated().map { offset, module in
            (module: module, rank: order.firstIndex(of: module.id) ?? order.count + offset)
        }
        return ranked.sorted { $0.rank < $1.rank }.map(\.module)
    }

    public func moveModules(from source: IndexSet, to destination: Int) {
        var ids = orderedModules.map(\.id)
        ids.move(fromOffsets: source, toOffset: destination)
        settings.moduleOrder = ids
    }

    public var enabledModules: [any NotchModule] {
        orderedModules.filter { !settings.disabledModuleIDs.contains($0.id) }
    }

    /// Modules with a tab in the expanded panel.
    public var panelModules: [any NotchModule] { enabledModules.filter(\.hasPanel) }

    /// Highest priority wins; ties go to the module listed first.
    public var activeModule: (any NotchModule)? {
        var best: (module: any NotchModule, priority: ActivityPriority)?
        for module in enabledModules where showsCompact(module.id) {
            guard let priority = module.compactPriority else { continue }
            if let current = best, current.priority >= priority { continue }
            best = (module, priority)
        }
        return best?.module
    }

    /// The module with a short expanded event to show, if any.
    public var alertingModule: (any NotchModule)? { enabledModules.first { $0.alertID != nil } }

    /// The tab shown in the expanded panel. Follows the active module until
    /// the user picks another one.
    public var selectedModule: (any NotchModule)? {
        let panels = panelModules
        return panels.first { $0.id == selection } ?? activeModule.flatMap { $0.hasPanel ? $0 : nil } ?? panels.first
    }

    public func select(_ id: String?) { selection = id }

    public func showsCompact(_ id: String) -> Bool { !settings.compactHiddenModuleIDs.contains(id) }

    public func setShowsCompact(_ isShown: Bool, id: String) {
        if isShown {
            settings.compactHiddenModuleIDs.remove(id)
        } else {
            settings.compactHiddenModuleIDs.insert(id)
        }
    }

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
    public var anyAlert: AnyView { AnyView(alert) }
    public var anyExpanded: AnyView { AnyView(expanded) }
    public var anySideControls: AnyView { AnyView(sideControls) }
}
