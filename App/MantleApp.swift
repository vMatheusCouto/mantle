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
            #if DEBUG
            Button(String("Preview Update")) { appDelegate.previewUpdate() }
            #endif
            Button("Quit Mantle") { NSApp.terminate(nil) }
        } label: {
            MenuBarLabel(appDelegate: appDelegate)
        }

        Settings {
            SettingsView(settings: appDelegate.settings, registry: appDelegate.registry, activities: appDelegate.activities, levels: appDelegate.levels, lockScreen: appDelegate.lockScreen, access: appDelegate.activityAccess, runSetup: appDelegate.showSetup)
        }
        .commands {
            // Quitting from here would also take the notch away, and without a
            // Dock icon it would look like a crash.
            CommandGroup(replacing: .appTermination) {
                Button("Close Settings") { NSApp.keyWindow?.performClose(nil) }
                    .keyboardShortcut("q")
            }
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
                appDelegate.welcome()
            }
    }
}
