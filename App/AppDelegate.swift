import AppKit
import MantleCore
import MantleWindow

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let settings = MantleSettings()
    private lazy var coordinator = NotchScreenCoordinator(settings: settings) { model in
        NotchRootView(model: model)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        coordinator.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        coordinator.stop()
    }
}
