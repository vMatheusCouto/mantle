import ActivityFeature
import AppIntents
import AppKit
import CalendarFeature
import ClipboardFeature
import MantleCore
import MantleWindow
import MediaFeature
import ShelfFeature
import StatusFeature
import TimerFeature

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let settings = MantleSettings()
    private let shelf = ShelfModule()
    private let timer = TimerModule()
    let activities = ActivityModule()
    var openSettings: () -> Void = {}
    private(set) lazy var activityAccess = ActivityAccess(module: activities)
    private(set) lazy var registry = ModuleRegistry(
        modules: Self.mediaModules + [
            timer, CalendarModule(), activities, shelf, ClipboardModule(), StatusModule(),
        ],
        settings: settings
    )
    private lazy var coordinator = NotchScreenCoordinator(settings: settings) { [registry, shelf, weak self] model in
        NotchRootView(model: model, registry: registry, shelf: shelf) { self?.openSettings() }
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
        registry.start()
        coordinator.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        coordinator.stop()
        registry.stop()
    }

    private static var mediaModules: [any NotchModule] {
        guard let script = Bundle.main.url(forResource: "now-playing", withExtension: "pl"),
              let frameworks = Bundle.main.privateFrameworksURL else { return [] }
        let library = frameworks.appending(path: "libNowPlayingBridge.dylib")
        return [MediaModule(helper: NowPlayingHelperLocation(script: script, library: library))]
    }
}
