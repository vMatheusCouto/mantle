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
    /// Looks there for lyrics that LRCLIB does not have.
    public var asksNetEase: Bool { didSet { defaults.set(asksNetEase, forKey: Key.asksNetEase) } }
    /// Lights up the open notch with the cover of the song, out of focus.
    public var blursCover: Bool { didSet { defaults.set(blursCover, forKey: Key.blursCover) } }
    /// Offers to install an app that is dragged to the notch.
    public var installsApps: Bool { didSet { defaults.set(installsApps, forKey: Key.installsApps) } }
    /// Blurs the desktop around the notch while it is open.
    public var blursBackground: Bool { didSet { defaults.set(blursBackground, forKey: Key.blursBackground) } }
    public var disabledModuleIDs: Set<String> {
        didSet { defaults.set(disabledModuleIDs.sorted(), forKey: Key.disabledModuleIDs) }
    }
    /// Modules that are off by default and were turned on.
    public var optedInModuleIDs: Set<String> {
        didSet { defaults.set(optedInModuleIDs.sorted(), forKey: Key.optedInModuleIDs) }
    }
    /// Shows volume and brightness in place of the system's own indicator.
    public var replacesSystemLevels: Bool {
        didSet { defaults.set(replacesSystemLevels, forKey: Key.replacesSystemLevels) }
    }
    /// Module identifiers in the order chosen by the user. May be incomplete.
    public var moduleOrder: [String] { didSet { defaults.set(moduleOrder, forKey: Key.moduleOrder) } }
    /// Modules that never show beside the closed notch.
    public var compactHiddenModuleIDs: Set<String> {
        didSet { defaults.set(compactHiddenModuleIDs.sorted(), forKey: Key.compactHiddenModuleIDs) }
    }
    /// Modules that never open the notch by themselves.
    public var alertHiddenModuleIDs: Set<String> {
        didSet { defaults.set(alertHiddenModuleIDs.sorted(), forKey: Key.alertHiddenModuleIDs) }
    }
    /// Whether the guided setup was finished or skipped.
    public var hasFinishedSetup: Bool { didSet { defaults.set(hasFinishedSetup, forKey: Key.hasFinishedSetup) } }
    /// Minutes before an event at which it appears.
    public var calendarLeadMinutes: Int { didSet { defaults.set(calendarLeadMinutes, forKey: Key.calendarLeadMinutes) } }
    public nonisolated static let calendarLeadChoices = [5, 10, 15, 30]
    /// Width of the open panel in points.
    public var panelWidth: Double { didSet { defaults.set(panelWidth, forKey: Key.panelWidth) } }
    public nonisolated static let panelWidthRange: ClosedRange<Double> = 360...440
    /// Strength of the blur around the open notch, from 0 to 1.
    public var backgroundBlurStrength: Double {
        didSet { defaults.set(backgroundBlurStrength, forKey: Key.backgroundBlurStrength) }
    }
    /// Taps the trackpad when the notch opens.
    public var playsHaptics: Bool { didSet { defaults.set(playsHaptics, forKey: Key.playsHaptics) } }
    /// Name of the keyboard shortcut that opens the notch.
    public var openShortcut: String { didSet { defaults.set(openShortcut, forKey: Key.openShortcut) } }

    /// Name of the keyboard shortcut that opens the clipboard history.
    public var clipboardShortcut: String { didSet { defaults.set(clipboardShortcut, forKey: Key.clipboardShortcut) } }

    /// How long paused media stays in the notch.
    public var mediaStay: MediaStay { didSet { defaults.set(mediaStay.rawValue, forKey: Key.mediaStay) } }

    /// Answers two fingers on the trackpad.
    public var answersSwipes: Bool { didSet { defaults.set(answersSwipes, forKey: Key.answersSwipes) } }

    /// Minutes of work between two breaks.
    public var focusMinutes: Int { didSet { defaults.set(focusMinutes, forKey: Key.focusMinutes) } }
    public nonisolated static let focusChoices = [15, 20, 25, 30, 45, 50, 60]
    /// Minutes of a short break. The long one takes three times as much.
    public var breakMinutes: Int { didSet { defaults.set(breakMinutes, forKey: Key.breakMinutes) } }
    public nonisolated static let breakChoices = [3, 5, 10, 15]

    @ObservationIgnored private let defaults: UserDefaults

    private enum Key {
        static let opensOnHover = "opensOnHover"
        static let hoverDelay = "hoverDelay"
        static let showsOnDisplaysWithoutNotch = "showsOnDisplaysWithoutNotch"
        static let progressiveBlur = "progressiveBlur"
        static let asksNetEase = "asksNetEase"
        static let installsApps = "installsApps"
        static let blursCover = "blursCover"
        static let blursBackground = "blursBackground"
        static let disabledModuleIDs = "disabledModuleIDs"
        static let optedInModuleIDs = "optedInModuleIDs"
        static let replacesSystemLevels = "replacesSystemLevels"
        static let moduleOrder = "moduleOrder"
        static let openShortcut = "openShortcut"
        static let clipboardShortcut = "clipboardShortcut"
        static let mediaStay = "mediaStay"
        static let answersSwipes = "answersSwipes"
        static let focusMinutes = "focusMinutes"
        static let breakMinutes = "breakMinutes"
        static let panelWidth = "panelWidth"
        static let backgroundBlurStrength = "backgroundBlurStrength"
        static let playsHaptics = "playsHaptics"
        static let alertHiddenModuleIDs = "alertHiddenModuleIDs"
        static let hasFinishedSetup = "hasFinishedSetup"
        static let calendarLeadMinutes = "calendarLeadMinutes"
        static let compactHiddenModuleIDs = "compactHiddenModuleIDs"
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        opensOnHover = defaults.object(forKey: Key.opensOnHover) as? Bool ?? true
        hoverDelay = defaults.object(forKey: Key.hoverDelay) as? Double ?? 0.15
        showsOnDisplaysWithoutNotch = defaults.object(forKey: Key.showsOnDisplaysWithoutNotch) as? Bool ?? true
        progressiveBlur = defaults.bool(forKey: Key.progressiveBlur)
        asksNetEase = defaults.bool(forKey: Key.asksNetEase)
        installsApps = defaults.object(forKey: Key.installsApps) as? Bool ?? true
        blursCover = defaults.bool(forKey: Key.blursCover)
        blursBackground = defaults.bool(forKey: Key.blursBackground)
        let width = defaults.object(forKey: Key.panelWidth) as? Double ?? 400
        panelWidth = min(max(width, Self.panelWidthRange.lowerBound), Self.panelWidthRange.upperBound)
        let strength = defaults.object(forKey: Key.backgroundBlurStrength) as? Double ?? 0.5
        backgroundBlurStrength = min(max(strength, 0), 1)
        openShortcut = defaults.string(forKey: Key.openShortcut) ?? "none"
        clipboardShortcut = defaults.string(forKey: Key.clipboardShortcut) ?? "optionV"
        mediaStay = defaults.string(forKey: Key.mediaStay).flatMap(MediaStay.init) ?? .fiveMinutes
        answersSwipes = defaults.object(forKey: Key.answersSwipes) as? Bool ?? true
        let focus = defaults.integer(forKey: Key.focusMinutes), rest = defaults.integer(forKey: Key.breakMinutes)
        focusMinutes = Self.focusChoices.contains(focus) ? focus : 25
        breakMinutes = Self.breakChoices.contains(rest) ? rest : 5
        playsHaptics = defaults.bool(forKey: Key.playsHaptics)
        optedInModuleIDs = Set(defaults.stringArray(forKey: Key.optedInModuleIDs) ?? [])
        replacesSystemLevels = defaults.bool(forKey: Key.replacesSystemLevels)
        alertHiddenModuleIDs = Set(defaults.stringArray(forKey: Key.alertHiddenModuleIDs) ?? [])
        hasFinishedSetup = defaults.bool(forKey: Key.hasFinishedSetup)
        let lead = defaults.integer(forKey: Key.calendarLeadMinutes)
        calendarLeadMinutes = Self.calendarLeadChoices.contains(lead) ? lead : 15
        moduleOrder = defaults.stringArray(forKey: Key.moduleOrder) ?? []
        compactHiddenModuleIDs = Set(defaults.stringArray(forKey: Key.compactHiddenModuleIDs) ?? ["calendar"])
        disabledModuleIDs = Set(defaults.stringArray(forKey: Key.disabledModuleIDs) ?? [])
    }
}
