import AppKit
import CalendarFeature
import ClipboardFeature
import MantleCore
import MantleWindow
import ShelfFeature
import StatusFeature
import TimerFeature

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let settings = MantleSettings()
    private let shelf = ShelfModule()
    private(set) lazy var registry = ModuleRegistry(
        modules: [TimerModule(), CalendarModule(), shelf, ClipboardModule(), StatusModule()],
        settings: settings
    )
    private lazy var coordinator = NotchScreenCoordinator(settings: settings) { [registry, shelf] model in
        NotchRootView(model: model, registry: registry, shelf: shelf)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        registry.start()
        coordinator.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        coordinator.stop()
        registry.stop()
    }
}
