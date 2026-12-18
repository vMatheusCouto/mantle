import AppKit
import MantleCore
import MantleWindow
import TimerFeature

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let settings = MantleSettings()
    private(set) lazy var registry = ModuleRegistry(modules: [TimerModule()], settings: settings)
    private lazy var coordinator = NotchScreenCoordinator(settings: settings) { [registry] model in
        NotchRootView(model: model, registry: registry)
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
