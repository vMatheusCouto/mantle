import Observation
import SwiftUI

@MainActor
@Observable
public final class ModuleRegistry {
    public let modules: [any NotchModule]
    /// Always on, and not among the choices in Settings.
    private let essentials: [any NotchModule]
    private let settings: MantleSettings
    private var selection: String?
    /// When a tab was last picked, until the notch opens on it.
    @ObservationIgnored private var picked: ContinuousClock.Instant?
    static let pickLasts: Duration = .seconds(10)
    @ObservationIgnored private var runningIDs: Set<String> = []
    @ObservationIgnored private var isStarted = false

    public init(modules: [any NotchModule], essentials: [any NotchModule] = [], settings: MantleSettings) {
        self.modules = modules
        self.essentials = essentials
        self.settings = settings
    }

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
        orderedModules.filter {
            $0.isOptIn ? settings.optedInModuleIDs.contains($0.id) : !settings.disabledModuleIDs.contains($0.id)
        }
    }

    public var panelModules: [any NotchModule] { enabledModules.filter(\.hasPanel) }

    public var activeModule: (any NotchModule)? { active(in: essentials + enabledModules) }

    private func active(in modules: [any NotchModule]) -> (any NotchModule)? {
        var best: (module: any NotchModule, priority: ActivityPriority)?
        for module in modules where showsCompact(module.id) {
            guard let priority = module.compactPriority else { continue }
            if let current = best, current.priority >= priority { continue }
            best = (module, priority)
        }
        return best?.module
    }

    public var alertingModule: (any NotchModule)? { (essentials + enabledModules).first { showsAlerts($0.id) && $0.alertID != nil } }

    public var selectedModule: (any NotchModule)? {
        let panels = panelModules
        return panels.first { $0.id == selection } ?? activeModule.flatMap { $0.hasPanel ? $0 : nil } ?? panels.first
    }

    public func select(_ id: String?) {
        selection = id
        picked = id == nil ? nil : .now
    }

    /// Opens on what the closed notch shows, unless a tab was picked just now for this.
    public func prepareToOpen(at time: ContinuousClock.Instant = .now) {
        defer { picked = nil }
        if let picked, picked.duration(to: time) < Self.pickLasts, panelModules.contains(where: { $0.id == selection }) { return }
        let alerting = alertingModule.flatMap { $0.hasPanel ? $0 : nil }
        // Kept while open, so the tab does not change under the pointer.
        selection = (alerting ?? active(in: panelModules) ?? selectedModule)?.id
    }

    public func didClose() { picked = nil }

    public func showsCompact(_ id: String) -> Bool { !settings.compactHiddenModuleIDs.contains(id) }

    public func setShowsCompact(_ isShown: Bool, id: String) {
        if isShown {
            settings.compactHiddenModuleIDs.remove(id)
        } else {
            settings.compactHiddenModuleIDs.insert(id)
        }
    }

    /// Whether the notch opens by itself for the module's short events.
    public func showsAlerts(_ id: String) -> Bool { !settings.alertHiddenModuleIDs.contains(id) }

    public func setShowsAlerts(_ isShown: Bool, id: String) {
        if isShown { settings.alertHiddenModuleIDs.remove(id) } else { settings.alertHiddenModuleIDs.insert(id) }
    }

    public func setEnabled(_ isEnabled: Bool, id: String) {
        if modules.first(where: { $0.id == id })?.isOptIn == true {
            if isEnabled { settings.optedInModuleIDs.insert(id) } else { settings.optedInModuleIDs.remove(id) }
        } else if isEnabled {
            settings.disabledModuleIDs.remove(id)
        } else {
            settings.disabledModuleIDs.insert(id)
        }
        if isStarted { syncRunningModules() }
    }

    public subscript(isEnabled id: String) -> Bool {
        get { enabledModules.contains { $0.id == id } }
        set { setEnabled(newValue, id: id) }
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
