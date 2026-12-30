import ActivityFeature
import MantleCore
import MediaFeature
import StatusFeature
import SwiftUI

struct SettingsView: View {
    let settings: MantleSettings
    let registry: ModuleRegistry
    let activities: ActivityModule
    let levels: LevelsModule
    let lockScreen: LockScreen?
    let access: ActivityAccess
    let runSetup: () -> Void

    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") {
                GeneralSettingsView(settings: settings, registry: registry, levels: levels, lockScreen: lockScreen, runSetup: runSetup)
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
            Tab("Integrations", systemImage: "puzzlepiece.extension") {
                IntegrationSettingsView()
            }
        }
        .frame(width: 480, height: 340)
    }
}

private struct AppearanceSettingsView: View {
    @Bindable var settings: MantleSettings

    var body: some View {
        Form {
            Section {
                Slider(value: $settings.panelWidth, in: MantleSettings.panelWidthRange) {
                    Text("Panel width")
                } minimumValueLabel: {
                    Text("Narrow")
                } maximumValueLabel: {
                    Text("Wide")
                }
                Toggle("Haptic feedback when the notch opens", isOn: $settings.playsHaptics)
            }
            Section("Blur") {
                Toggle(isOn: $settings.progressiveBlur) {
                    Text("Progressive blur")
                    Text("Fades the open notch from black into glass.")
                }
                Toggle(isOn: $settings.blursCover) {
                    Text("Blurred cover")
                    Text("Lights the open notch with the cover of the song.")
                }
                Toggle(isOn: $settings.blursBackground) {
                    Text("Blur desktop around the notch")
                    Text("Softens the menu bar while the notch is open.")
                }
                Slider(value: $settings.backgroundBlurStrength, in: 0...1) {
                    Text("Strength")
                } minimumValueLabel: {
                    Text("Subtle")
                } maximumValueLabel: {
                    Text("Strong")
                }
                .disabled(!settings.blursBackground)
            }
        }
        .formStyle(.grouped)
    }
}

private struct ActivitySettingsView: View {
    @Bindable var activities: ActivityModule
    @Bindable var access: ActivityAccess

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $access.isRequested) {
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
                        Toggle(source, isOn: $activities[allows: source])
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
    @Bindable var registry: ModuleRegistry

    var body: some View {
        List {
            Section {
                ForEach(registry.orderedModules, id: \.id) { module in
                    Toggle(isOn: $registry[isEnabled: module.id]) {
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
                ForEach(registry.enabledModules.filter { $0.hasCompact && !$0.isOptIn }, id: \.id) { module in
                    Toggle(isOn: $registry[showsCompact: module.id]) {
                        Label { Text(module.title) } icon: { Image(systemName: module.symbolName) }
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .toggleStyle(.switch)
                    .controlSize(.small)
                }
            }
            Section {
                ForEach(registry.enabledModules.filter(\.hasAlerts), id: \.id) { module in
                    Toggle(isOn: $registry[showsAlerts: module.id]) {
                        Label { Text(module.title) } icon: { Image(systemName: module.symbolName) }
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .toggleStyle(.switch)
                    .controlSize(.small)
                }
            } header: {
                Text("Open the notch for news")
            } footer: {
                Text("Opens for a few seconds, such as when a timer ends or a call starts.")
            }
        }
    }
}

private struct GeneralSettingsView: View {
    @Bindable var settings: MantleSettings
    @Bindable var registry: ModuleRegistry
    let levels: LevelsModule
    let lockScreen: LockScreen?
    let runSetup: () -> Void
    @State private var loginItem = LoginItem()

    var body: some View {
        Form {
            Section {
                Toggle("Open at login", isOn: $loginItem.isOn)
                if let error = loginItem.error {
                    Text(error).font(.callout).foregroundStyle(.secondary)
                }
                Toggle("Show on displays without a notch", isOn: $settings.showsOnDisplaysWithoutNotch)
            }
            Section("Trackpad") {
                Toggle(isOn: $settings.answersSwipes) {
                    Text("Swipe on the notch")
                    Text("Sideways changes the song. Down opens the notch, and up closes it.")
                }
            }
            Section("Focus") {
                Picker("Focus for", selection: $settings.focusMinutes) {
                    ForEach(MantleSettings.focusChoices, id: \.self) { Text("\($0) minutes") }
                }
                Picker("Break for", selection: $settings.breakMinutes) {
                    ForEach(MantleSettings.breakChoices, id: \.self) { Text("\($0) minutes") }
                }
            }
            Section("File Dock") {
                Toggle(isOn: $settings.installsApps) {
                    Text("Install apps from the notch")
                    Text("Drop an app or its .dmg on Install, and Finder copies it to Applications.")
                }
                .disabled(!registry[isEnabled: "shelf"])
            }
            Section("Media") {
                Picker("Keep paused media for", selection: $settings.mediaStay) {
                    ForEach(MediaStay.allCases) { Text($0.title).tag($0) }
                }
            }
            if let lockScreen, LockScreen.isAvailable {
                Section("Lock Screen") {
                    Toggle(isOn: Bindable(lockScreen).isOn) {
                        Text("Show music and lyrics")
                        Text("Works with Apple Music and Spotify. Lyrics are looked up on lrclib.net.")
                    }
                    .disabled(!registry[isEnabled: "media"])
                    Toggle(isOn: $settings.asksNetEase) {
                        Text("Search NetEase too")
                        Text("When lrclib.net has no lyrics, sends the title and artist to this music service in China.")
                    }
                    .disabled(!registry[isEnabled: "media"] || !lockScreen.isOn)
                }
            }
            Section("Calendar") {
                Picker("Show events before they start", selection: $settings.calendarLeadMinutes) {
                    ForEach(MantleSettings.calendarLeadChoices, id: \.self) { minutes in
                        Text(Duration.seconds(minutes * 60), format: .units(allowed: [.minutes], width: .wide)).tag(minutes)
                    }
                }
            }
            Section("Volume and Brightness") {
                Toggle(isOn: $registry[isEnabled: levels.id]) {
                    Text("Show in the notch")
                    Text("Appears beside the notch as you change them.")
                }
                Toggle(isOn: $settings.replacesSystemLevels) {
                    Text("Replace the macOS indicator")
                    Text("Mantle answers the volume and brightness keys, so you see only one bar.")
                }
                .disabled(!registry[isEnabled: levels.id])
                if levels.needsPermission {
                    LabeledContent(permissionHint) {
                        Button("Open System Settings") { levels.openPermissionSettings() }
                    }
                }
            }
            Section("Keyboard") {
                shortcutPicker("Shortcut to open the notch", choices: NotchShortcut.opensNotch, selection: $settings.openShortcut)
                shortcutPicker("Shortcut to open the clipboard", choices: NotchShortcut.opensClipboard, selection: $settings.clipboardShortcut)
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
                LabeledContent("Version") {
                    HStack {
                        Text(verbatim: Bundle.main.shortVersion)
                        Button("What’s New") {
                            Task { await Updater.shared.module.showNews(WhatsNew.points, of: Bundle.main.shortVersion) }
                        }
                    }
                }
                LabeledContent("Guided setup") {
                    Button("Run Again…") { runSetup() }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { levels.refreshPermission() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            levels.refreshPermission()
        }
        .task(id: levels.needsPermission) { await levels.waitForPermission() }
    }

    private var permissionHint: LocalizedStringKey {
        if #available(macOS 27.3, *) {
            "In System Settings, click +, choose Mantle and then Override System Protections."
        } else {
            "Allow Mantle in Accessibility to finish."
        }
    }

    private func shortcutPicker(_ title: LocalizedStringKey, choices: [NotchShortcut], selection: Binding<String>) -> some View {
        Picker(title, selection: selection) {
            ForEach(choices) { shortcut in
                (shortcut.symbols.map { Text(verbatim: $0) } ?? Text("None")).tag(shortcut.rawValue)
            }
        }
    }
}

extension MediaStay {
    fileprivate var title: LocalizedStringKey {
        switch self {
        case .none: "Don’t Keep"
        case .oneMinute: "1 Minute"
        case .fiveMinutes: "5 Minutes"
        case .fifteenMinutes: "15 Minutes"
        case .oneHour: "1 Hour"
        case .always: "Until the Player Closes"
        }
    }
}

extension ModuleRegistry {
    fileprivate subscript(showsCompact id: String) -> Bool {
        get { showsCompact(id) }
        set { setShowsCompact(newValue, id: id) }
    }

    fileprivate subscript(showsAlerts id: String) -> Bool {
        get { showsAlerts(id) }
        set { setShowsAlerts(newValue, id: id) }
    }
}

extension ActivityModule {
    fileprivate subscript(allows source: String) -> Bool {
        get { !blockedSources.contains(source) }
        set { setBlocked(!newValue, source: source) }
    }
}

private extension Bundle {
    var shortVersion: String {
        object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
    }
}
