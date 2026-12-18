import ActivityFeature
import MantleCore
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    let settings: MantleSettings
    let registry: ModuleRegistry
    let activities: ActivityModule
    let access: ActivityAccess

    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") {
                GeneralSettingsView(settings: settings)
            }
            Tab("Appearance", systemImage: "paintbrush") {
                AppearanceSettingsView(settings: settings)
            }
            Tab("Modules", systemImage: "square.grid.2x2") {
                ModuleSettingsView(registry: registry)
            }
            Tab("Activities", systemImage: "app.badge") {
                ActivitySettingsView(activities: activities, access: access)
            }
        }
        .frame(width: 480, height: 340)
    }
}

private struct AppearanceSettingsView: View {
    @Bindable var settings: MantleSettings

    var body: some View {
        Form {
            Toggle(isOn: $settings.progressiveBlur) {
                Text("Progressive blur")
                Text("Fades the open notch from black into glass.")
            }
            Toggle(isOn: $settings.blursBackground) {
                Text("Blur desktop around the notch")
                Text("Softens the menu bar while the notch is open.")
            }
        }
        .formStyle(.grouped)
    }
}

private struct ActivitySettingsView: View {
    let activities: ActivityModule
    let access: ActivityAccess

    var body: some View {
        Form {
            Section {
                Toggle(isOn: Binding { access.isOn } set: { isOn in Task { await access.set(isOn) } }) {
                    Text("Allow other apps to show activities")
                    Text("Adds a background item that receives activities and passes them to Mantle.")
                }
                if access.needsApproval {
                    LabeledContent("Allow Mantle in Login Items to finish.") {
                        Button("Open System Settings") { access.openSystemSettings() }
                    }
                }
                if let error = access.error {
                    Text(error).font(.callout).foregroundStyle(.secondary)
                }
            }
            if !activities.knownSources.isEmpty {
                Section("Apps") {
                    ForEach(activities.knownSources, id: \.self) { source in
                        Toggle(source, isOn: Binding {
                            !activities.blockedSources.contains(source)
                        } set: {
                            activities.setBlocked(!$0, source: source)
                        })
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { access.refreshApproval() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            access.refreshApproval()
        }
    }
}

private struct ModuleSettingsView: View {
    let registry: ModuleRegistry

    var body: some View {
        List {
            Section {
                ForEach(registry.orderedModules, id: \.id) { module in
                    Toggle(isOn: isEnabled(module.id)) {
                        Label { Text(module.title) } icon: { Image(systemName: module.symbolName) }
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .toggleStyle(.switch)
                    .controlSize(.small)
                }
                .onMove { registry.moveModules(from: $0, to: $1) }
            } footer: {
                Text("Drag to change the order of the modules in the notch.")
            }
            Section("Show beside the closed notch") {
                ForEach(registry.enabledModules.filter(\.hasCompact), id: \.id) { module in
                    Toggle(isOn: showsCompact(module.id)) {
                        Label { Text(module.title) } icon: { Image(systemName: module.symbolName) }
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .toggleStyle(.switch)
                    .controlSize(.small)
                }
            }
        }
    }

    private func showsCompact(_ id: String) -> Binding<Bool> {
        Binding {
            registry.showsCompact(id)
        } set: {
            registry.setShowsCompact($0, id: id)
        }
    }

    private func isEnabled(_ id: String) -> Binding<Bool> {
        Binding {
            registry.enabledModules.contains { $0.id == id }
        } set: {
            registry.setEnabled($0, id: id)
        }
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
