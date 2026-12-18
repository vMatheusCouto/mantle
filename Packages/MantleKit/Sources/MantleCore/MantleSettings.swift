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

    @ObservationIgnored private let defaults: UserDefaults

    private enum Key {
        static let opensOnHover = "opensOnHover"
        static let hoverDelay = "hoverDelay"
        static let showsOnDisplaysWithoutNotch = "showsOnDisplaysWithoutNotch"
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        opensOnHover = defaults.object(forKey: Key.opensOnHover) as? Bool ?? true
        hoverDelay = defaults.object(forKey: Key.hoverDelay) as? Double ?? 0.15
        showsOnDisplaysWithoutNotch = defaults.object(forKey: Key.showsOnDisplaysWithoutNotch) as? Bool ?? true
    }
}
