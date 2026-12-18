import AppKit
import MantleWindow

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private lazy var coordinator = NotchScreenCoordinator { screen in
        NotchRootView(geometry: screen.notchGeometry)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        coordinator.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        coordinator.stop()
    }
}
