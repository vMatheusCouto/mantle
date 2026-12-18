import SwiftUI

@main
struct MantleApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("Mantle", systemImage: "rectangle.topthird.inset.filled") {
            SettingsLink()
                .keyboardShortcut(",")
            Divider()
            if Updater.shared.isAvailable {
                Button("Check for Updates…") { Updater.shared.checkForUpdates() }
            }
            Button("Quit Mantle") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        }

        Settings {
            SettingsView(settings: appDelegate.settings, registry: appDelegate.registry, activities: appDelegate.activities, access: appDelegate.activityAccess)
        }
    }
}
