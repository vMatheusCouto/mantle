import ActivityFeature
import AppIntents
import AppKit
import CalendarFeature
import ClipboardFeature
import LiveFeature
import MantleCore
import MantleWindow
import MediaFeature
import SetupFeature
import ShelfFeature
import StatusFeature
import TimerFeature

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let settings = MantleSettings()
    private lazy var shelf = ShelfModule(settings: settings)
    private let clipboard = ClipboardModule()
    private lazy var timer = TimerModule(settings: settings)
    let activities = ActivityModule()
    private(set) lazy var calendar = CalendarModule(settings: settings)
    private(set) lazy var levels = LevelsModule(settings: settings)
    var openSettings: () -> Void = {}
    private(set) lazy var activityAccess = ActivityAccess(module: activities)
    private(set) lazy var registry = ModuleRegistry(
        modules: Self.mediaModules(settings: settings) + [
            timer, calendar, activities, shelf, clipboard, StatusModule(), CallModule(), RecordingModule(), levels,
        ],
        essentials: [Updater.shared.module],
        settings: settings
    )
    private lazy var coordinator = NotchScreenCoordinator(settings: settings) { [registry, shelf, weak self] model in
        NotchRootView(model: model, registry: registry, shelf: shelf) { self?.openSettings() }
    }

    private(set) lazy var lockScreen = registry.modules.lazy.compactMap { $0 as? MediaModule }.first.map { LockScreen(media: $0) }

    private let setup = SetupStage()
    private lazy var shortcut = GlobalShortcut(id: 1) { [weak self] in self?.coordinator.toggle() }
    private lazy var clipboardShortcut = GlobalShortcut(id: 2) { [weak self] in
        guard let self else { return }
        coordinator.toggleKeyboard(for: clipboard, in: registry)
    }

    /// The version that ran before, or an empty string if it was too old to say.
    /// Nil on a first launch.
    /// Read before anything else can save a setting.
    private let previousVersion = AppDelegate.recordVersion()

    func applicationWillFinishLaunching(_ notification: Notification) {
        AppDependencyManager.shared.add(dependency: self.timer)
        AppDependencyManager.shared.add(dependency: self.activities)
        _ = activityAccess
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            if url.scheme == "mantle", url.host() == "settings" { openSettings() } else { activities.open(url) }
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Updater.shared.start()
        levels.canShow = { [weak self] in self?.coordinator.hasClosedNotch ?? false }
        timer.onTyping = { [weak self] isTyping in
            guard let self else { return }
            if isTyping { coordinator.takeKeyboard(for: timer, in: registry) } else { coordinator.releaseKeyboard() }
        }
        registry.start()
        coordinator.start()
        observeShortcuts()
        _ = lockScreen
    }

    private func observeShortcuts() {
        let (notch, history) = withObservationTracking {
            // Leaves the keys to other apps while the clipboard is turned off.
            let hasClipboard = registry.enabledModules.contains { $0.id == clipboard.id }
            return (settings.openShortcut, hasClipboard ? settings.clipboardShortcut : "none")
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeShortcuts() }
        }
        shortcut.register(NotchShortcut(rawValue: notch) ?? .none)
        clipboardShortcut.register(NotchShortcut(rawValue: history) ?? .none)
    }

    /// Says that Mantle was updated, then goes on to the setup if it was never done.
    func welcome() {
        let version = Bundle.main.version
        Task {
            if let previousVersion, previousVersion != version.id {
                // Lets the notch settle first.
                try? await Task.sleep(for: .seconds(1))
                await Updater.shared.module.celebrate(version.name, news: WhatsNew.points)
                try? await Task.sleep(for: .seconds(0.35))
            }
            if !settings.hasFinishedSetup { showSetup() }
        }
    }

    #if DEBUG
    /// Plays an update without one, up to the setup it may lead to.
    func previewUpdate() {
        let module = Updater.shared.module, version = Bundle.main.version.name
        module.offer(version) { [weak self] installs in
            guard installs else { return }
            Task {
                for step in 1...20 {
                    try? await Task.sleep(for: .milliseconds(150))
                    module.load(Double(step) / 20)
                }
                await module.install()
                await module.celebrate(version, news: WhatsNew.points)
                try? await Task.sleep(for: .seconds(0.35))
                self?.showSetup()
            }
        }
    }
    #endif

    private static func recordVersion() -> String? {
        let defaults = UserDefaults.standard, key = "lastVersion"
        let isNew = (defaults.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "") ?? [:]).isEmpty
        let previous = defaults.string(forKey: key)
        defaults.set(Bundle.main.version.id, forKey: key)
        return isNew ? nil : previous ?? ""
    }

    func showSetup() {
        coordinator.isAway = true
        setup.show(settings: settings, registry: registry, calendar: calendar, levels: levels, lockScreen: lockScreen) { [weak self] in
            guard let self else { return }
            settings.hasFinishedSetup = true
            coordinator.isAway = false
            // Open for a moment, so it is clear where to look.
            coordinator.introduce()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        coordinator.stop()
        registry.stop()
    }

    private static func mediaModules(settings: MantleSettings) -> [any NotchModule] {
        guard let script = Bundle.main.url(forResource: "now-playing", withExtension: "pl"),
              let frameworks = Bundle.main.privateFrameworksURL else { return [] }
        let library = frameworks.appending(path: "libNowPlayingBridge.dylib")
        return [MediaModule(helper: NowPlayingHelperLocation(script: script, library: library), settings: settings)]
    }
}

extension Bundle {
    /// The name people know, and an identifier that also tells betas apart.
    fileprivate var version: (name: String, id: String) {
        let name = object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let build = object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        return (name, "\(name) (\(build))")
    }
}
