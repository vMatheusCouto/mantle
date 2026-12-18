import SwiftUI

@main
struct MantleApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            SettingsLink()
                .keyboardShortcut(",")
            Divider()
            if Updater.shared.isAvailable {
                Button("Check for Updates…") { Updater.shared.checkForUpdates() }
            }
            Button("Quit Mantle") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        } label: {
            MenuBarLabel(appDelegate: appDelegate)
        }

        Settings {
            SettingsView(settings: appDelegate.settings, registry: appDelegate.registry, activities: appDelegate.activities, access: appDelegate.activityAccess)
        }
    }
}

/// Always on screen, so it can lend the scene's way of opening Settings to the
/// notch, which lives outside any scene.
private struct MenuBarLabel: View {
    let appDelegate: AppDelegate
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Label("Mantle", systemImage: "rectangle.topthird.inset.filled")
            .onAppear {
                appDelegate.openSettings = {
                    NSApp.activate()
                    openSettings()
                }
            }
    }
}
