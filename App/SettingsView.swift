import MantleCore
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    let settings: MantleSettings

    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") {
                GeneralSettingsView(settings: settings)
            }
        }
        .frame(width: 480, height: 340)
    }
}

private struct GeneralSettingsView: View {
    @Bindable var settings: MantleSettings
    @State private var launchesAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        Form {
            Section {
                Toggle("Open at login", isOn: Binding(get: { launchesAtLogin }, set: setLaunchesAtLogin))
                if let loginError {
                    Text(loginError).font(.callout).foregroundStyle(.secondary)
                }
                Toggle("Show on displays without a notch", isOn: $settings.showsOnDisplaysWithoutNotch)
            }
            Section("Pointer") {
                Toggle("Open when hovering over the notch", isOn: $settings.opensOnHover)
                Slider(value: $settings.hoverDelay, in: 0...1) {
                    Text("Hover delay")
                } minimumValueLabel: {
                    Text("None")
                } maximumValueLabel: {
                    Text("1 s")
                }
                .disabled(!settings.opensOnHover)
            }
            Section {
                LabeledContent("Version", value: Bundle.main.shortVersion)
            }
        }
        .formStyle(.grouped)
    }

    private func setLaunchesAtLogin(_ isEnabled: Bool) {
        do {
            if isEnabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            loginError = nil
        } catch {
            loginError = error.localizedDescription
        }
        launchesAtLogin = SMAppService.mainApp.status == .enabled
    }
}

private extension Bundle {
    var shortVersion: String {
        object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
    }
}
