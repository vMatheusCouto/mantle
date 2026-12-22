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
    private let shelf = ShelfModule()
    private let clipboard = ClipboardModule()
    private let timer = TimerModule()
    let activities = ActivityModule()
    private(set) lazy var calendar = CalendarModule(settings: settings)
    private(set) lazy var levels = LevelsModule(settings: settings)
    var openSettings: () -> Void = {}
    private(set) lazy var activityAccess = ActivityAccess(module: activities)
    private(set) lazy var registry = ModuleRegistry(
        modules: Self.mediaModules(settings: settings) + [
            timer, calendar, activities, shelf, clipboard, StatusModule(), CallModule(), RecordingModule(), levels,
        ],
        settings: settings
    )
    private lazy var coordinator = NotchScreenCoordinator(settings: settings) { [registry, shelf, weak self] model in
        NotchRootView(model: model, registry: registry, shelf: shelf) { self?.openSettings() }
    }

    private let setup = SetupStage()
    private lazy var shortcut = GlobalShortcut(id: 1) { [weak self] in self?.coordinator.toggle() }
    private lazy var clipboardShortcut = GlobalShortcut(id: 2) { [weak self] in
        guard let self else { return }
        coordinator.toggleKeyboard(for: clipboard, in: registry)
    }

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
        registry.start()
        coordinator.start()
        observeShortcuts()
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

    func showSetup() {
        coordinator.isAway = true
        setup.show(settings: settings, registry: registry, calendar: calendar, levels: levels) { [weak self] in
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
