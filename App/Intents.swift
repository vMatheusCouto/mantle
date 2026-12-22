import ActivityFeature
import AppIntents
import MantleSDK
import TimerFeature

struct IntentFailure: Error, CustomLocalizedStringResourceConvertible {
    let localizedStringResource: LocalizedStringResource
}

struct StartTimerIntent: AppIntent {
    static let title: LocalizedStringResource = "Start Timer"
    static let description = IntentDescription("Starts a countdown in the notch.")

    @Parameter(title: "Minutes", default: 5, inclusiveRange: (1, 1440)) var minutes: Int
    @Dependency private var timer: TimerModule

    static var parameterSummary: some ParameterSummary { Summary("Start a \(\.$minutes) minute timer") }

    @MainActor func perform() async throws -> some IntentResult {
        timer.begin(minutes: minutes)
        return .result()
    }
}

struct ShowActivityIntent: AppIntent {
    static let title: LocalizedStringResource = "Show Activity"
    static let description = IntentDescription("Shows or updates an activity in the notch.")

    @Parameter(title: "Title") var activityTitle: String
    @Parameter(title: "Identifier", default: "shortcut") var identifier: String
    @Parameter(title: "Subtitle") var subtitle: String?
    @Parameter(title: "Symbol", default: "sparkles") var symbol: String
    @Parameter(title: "Progress", inclusiveRange: (0, 1)) var progress: Double?
    @Parameter(title: "Open the Notch", default: false) var opensNotch: Bool
    @Dependency private var activities: ActivityModule

    static var parameterSummary: some ParameterSummary {
        Summary("Show \(\.$activityTitle) in the notch") {
            \.$identifier
            \.$subtitle
            \.$symbol
            \.$progress
            \.$opensNotch
        }
    }

    @MainActor func perform() async throws -> some IntentResult {
        let activity = Activity(
            id: identifier,
            title: activityTitle,
            subtitle: subtitle,
            symbolName: symbol,
            progress: progress.map { .determinate($0) },
            opensNotch: opensNotch
        )
        if let reason = activities.publish(activity, source: "shortcuts") {
            throw IntentFailure(localizedStringResource: "\(reason)")
        }
        return .result()
    }
}

struct EndActivityIntent: AppIntent {
    static let title: LocalizedStringResource = "End Activity"
    static let description = IntentDescription("Removes an activity from the notch.")

    @Parameter(title: "Identifier", default: "shortcut") var identifier: String
    @Dependency private var activities: ActivityModule

    static var parameterSummary: some ParameterSummary { Summary("End activity \(\.$identifier)") }

    @MainActor func perform() async throws -> some IntentResult {
        activities.end(identifier, source: "shortcuts")
        return .result()
    }
}

struct MantleShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartTimerIntent(),
            phrases: ["Start a timer in \(.applicationName)"],
            shortTitle: "Start Timer",
            systemImageName: "timer"
        )
    }
}
