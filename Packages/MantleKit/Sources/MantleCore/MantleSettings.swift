import Foundation
import Observation

/// User preferences, loaded once and written through to `UserDefaults`.
@MainActor
@Observable
public final class MantleSettings {
    public var opensOnHover: Bool { didSet { defaults.set(opensOnHover, forKey: Key.opensOnHover) } }
    /// Seconds the pointer must rest on the notch before it opens.
    public var hoverDelay: Double { didSet { defaults.set(hoverDelay, forKey: Key.hoverDelay) } }
    public var showsOnDisplaysWithoutNotch: Bool {
        didSet { defaults.set(showsOnDisplaysWithoutNotch, forKey: Key.showsOnDisplaysWithoutNotch) }
    }
    /// Fades the open notch from black at the top into glass at the bottom.
    public var progressiveBlur: Bool { didSet { defaults.set(progressiveBlur, forKey: Key.progressiveBlur) } }
    /// Blurs the desktop around the notch while it is open.
    public var blursBackground: Bool { didSet { defaults.set(blursBackground, forKey: Key.blursBackground) } }
    public var disabledModuleIDs: Set<String> {
        didSet { defaults.set(disabledModuleIDs.sorted(), forKey: Key.disabledModuleIDs) }
    }
    /// Module identifiers in the order chosen by the user. May be incomplete.
    public var moduleOrder: [String] { didSet { defaults.set(moduleOrder, forKey: Key.moduleOrder) } }
    /// Modules that never show beside the closed notch.
    public var compactHiddenModuleIDs: Set<String> {
        didSet { defaults.set(compactHiddenModuleIDs.sorted(), forKey: Key.compactHiddenModuleIDs) }
    }

    @ObservationIgnored private let defaults: UserDefaults

    private enum Key {
        static let opensOnHover = "opensOnHover"
        static let hoverDelay = "hoverDelay"
        static let showsOnDisplaysWithoutNotch = "showsOnDisplaysWithoutNotch"
        static let progressiveBlur = "progressiveBlur"
        static let blursBackground = "blursBackground"
        static let disabledModuleIDs = "disabledModuleIDs"
        static let moduleOrder = "moduleOrder"
        static let compactHiddenModuleIDs = "compactHiddenModuleIDs"
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        opensOnHover = defaults.object(forKey: Key.opensOnHover) as? Bool ?? true
        hoverDelay = defaults.object(forKey: Key.hoverDelay) as? Double ?? 0.15
        showsOnDisplaysWithoutNotch = defaults.object(forKey: Key.showsOnDisplaysWithoutNotch) as? Bool ?? true
        progressiveBlur = defaults.bool(forKey: Key.progressiveBlur)
        blursBackground = defaults.bool(forKey: Key.blursBackground)
        moduleOrder = defaults.stringArray(forKey: Key.moduleOrder) ?? []
        compactHiddenModuleIDs = Set(defaults.stringArray(forKey: Key.compactHiddenModuleIDs) ?? ["calendar"])
        disabledModuleIDs = Set(defaults.stringArray(forKey: Key.disabledModuleIDs) ?? [])
    }
}
