import CalendarFeature
import MantleCore
import MantleDesign
import MantleWindow
import MediaFeature
import ShelfFeature
import StatusFeature
import SwiftUI

enum SetupStep: Int, CaseIterable {
    case hello, music, moments, choose, look, calendar, levels, lock, install, login, finish

    var title: LocalizedStringKey {
        switch self {
        case .hello: "Meet your notch."
        case .music: "Your music, always close."
        case .moments: "It speaks up when it matters."
        case .choose: "Make it yours."
        case .look: "Pick your look."
        case .calendar: "Never miss what’s next."
        case .levels: "Volume and brightness, too."
        case .lock: "Even when it’s locked."
        case .install: "Drop an app. It’s installed."
        case .login: "Always there."
        case .finish: "Now you try."
        }
    }

    var detail: LocalizedStringKey {
        switch self {
        case .hello: "Music, timers, calls and files, right where you’re looking."
        case .music: "See what’s playing, and control it from any app."
        case .moments: "The notch opens when a timer ends, then gets out of the way."
        case .choose: "Choose what the notch shows. You can change this anytime."
        case .look: "That’s your own desktop behind it."
        case .calendar: "See your next event and join with one click."
        case .levels: "A small bar in the notch as you change them."
        case .lock: "Your music and its lyrics, on the lock screen."
        case .install: "Drag it to the notch and let go on Install."
        case .login: "Have the notch ready every time you start your Mac."
        case .finish: "Move the pointer up to the notch."
        }
    }

    /// Muted, like the print of the cover, so no step is louder than another.
    private func tone(_ red: Double, _ green: Double, _ blue: Double) -> Color { Color(red: red, green: green, blue: blue) }

    /// More of the song joins as there is more to show.
    var layers: Set<StageScore.Layer> {
        switch self {
        // Music holds its breath until the notch has the song.
        case .hello, .music, .look, .finish: [.air]
        case .moments, .calendar, .install, .login: [.air, .motion]
        case .choose, .levels, .lock: [.air, .motion, .pulse]
        }
    }

    static let white = [Color(white: 0.6), Color(red: 0.42, green: 0.46, blue: 0.54), Color(red: 0.46, green: 0.45, blue: 0.53)]

    /// Of the light: middle, left and right.
    var colors: [Color] {
        switch self {
        // Only white light, until there is something to show.
        case .hello: Self.white
        // Of the cover.
        case .music, .lock: [tone(0.36, 0.52, 0.72), tone(0.27, 0.43, 0.66), tone(0.44, 0.52, 0.68)]
        case .moments: [tone(0.50, 0.49, 0.82), tone(0.40, 0.36, 0.68), tone(0.56, 0.48, 0.74)]
        case .choose, .look: [tone(0.30, 0.52, 0.70), tone(0.26, 0.54, 0.60), tone(0.36, 0.42, 0.68)]
        case .calendar: [tone(0.74, 0.36, 0.38), tone(0.62, 0.32, 0.46), tone(0.72, 0.44, 0.36)]
        case .levels: [tone(0.34, 0.58, 0.72), tone(0.28, 0.46, 0.70), tone(0.38, 0.62, 0.64)]
        case .install: [tone(0.34, 0.62, 0.42), tone(0.28, 0.52, 0.46), tone(0.44, 0.62, 0.40)]
        case .login: [tone(0.36, 0.60, 0.50), tone(0.30, 0.52, 0.56), tone(0.46, 0.60, 0.48)]
        // The white of the start, warmed by all that came between.
        case .finish: [tone(0.62, 0.60, 0.60), tone(0.36, 0.48, 0.66), tone(0.64, 0.46, 0.42)]
        }
    }
}

/// Someone's first minute with the notch. Fills the display, dark except for
/// the light of the notch, with one idea at a time.
struct SetupView: View {
    let settings: MantleSettings
    let registry: ModuleRegistry
    let calendar: CalendarModule
    let levels: LevelsModule
    /// Its step is left out without one.
    let lockScreen: LockScreen?
    let notch: StageNotch
    /// Whether macOS is asking for something, so its window needs the room.
    let onAsk: (Bool) -> Void
    /// Leaves for System Settings, or comes back.
    let onErrand: (Errand?) -> Void
    /// Lets macOS ask whether Mantle may control Finder.
    let askForFinder: () async -> Bool
    let onFinish: () -> Void
    @State private var step: SetupStep
    @State private var trace: CGFloat = 0
    @State private var isLit = false
    @State private var glow = 1.0
    @State private var isReady = false
    @State private var hasOpened = false
    @State private var loginItem = LoginItem()
    /// Volume and brightness are in, so it is about the bar of macOS.
    @State private var asksAboutBar = false
    /// Steps with an answer, which can always be changed.
    @State private var answered: Set<SetupStep> = []
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        settings: MantleSettings, registry: ModuleRegistry, calendar: CalendarModule, levels: LevelsModule, lockScreen: LockScreen? = nil,
        notch: StageNotch, step: SetupStep = .hello,
        onAsk: @escaping (Bool) -> Void = { _ in }, onErrand: @escaping (Errand?) -> Void = { _ in },
        askForFinder: @escaping () async -> Bool = AppInstaller.requestPermission, onFinish: @escaping () -> Void
    ) {
        self.settings = settings
        self.registry = registry
        self.calendar = calendar
        self.levels = levels
        self.lockScreen = lockScreen
        self.notch = notch
        self.onAsk = onAsk
        self.onErrand = onErrand
        self.askForFinder = askForFinder
        self.onFinish = onFinish
        _step = State(initialValue: step)
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .top) {
                if notch.errand == nil {
                    darkness
                    if step == .look, settings.blursBackground {
                        NotchBackdrop(strength: settings.backgroundBlurStrength).transition(.opacity)
                    }
                    // The white light draws back as the first song brings color.
                    let isWhite = step == .hello || step == .music && !notch.isPlaying
                    StageLight(colors: SetupStep.white, model: notch.model, isLit: isLit && isWhite)
                    StageLight(
                        // Waits in the color it will have.
                        colors: step == .hello ? SetupStep.music.colors : step.colors,
                        model: notch.model, isLit: isLit && !isWhite && step != .look
                    )
                    .opacity(glow)
                    NotchTrace(notch: notch.model.geometry.notchRect.size, progress: trace, isOver: isLit)
                }
                StageNotchView(notch: notch)
                if let errand = notch.errand {
                    ErrandCard(errand: errand) { onErrand(nil) }
                        .padding(.top, notch.model.bodySize.height + 12)
                        .animation(Motion.resolved(Motion.compact, reduceMotion: reduceMotion), value: notch.model.bodySize.height)
                } else if isReady {
                    words(in: proxy.size.height)
                    corners.transition(.opacity)
                }
            }
            .onContinuousHover { phase in
                if case .active(let point) = phase {
                    notch.pointerMoved(to: CGPoint(x: point.x - proxy.size.width / 2, y: point.y))
                } else {
                    notch.pointerMoved(to: nil)
                }
            }
        }
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
        .environment(\.controlActiveState, .key)
        .task {
            // Darkness, a line of light that finds the notch, then its glow and the words.
            try? await Task.sleep(for: .seconds(0.7))
            let isOpening = step == .hello && !reduceMotion
            notch.score.start(withSwell: isOpening)
            if isOpening {
                // The two ends meet as the first chord sounds.
                withAnimation(.timingCurve(0.6, 0, 0.3, 1, duration: 2.4)) { trace = 1 }
                try? await Task.sleep(for: .seconds(max(-notch.score.time, 0)))
            }
            isLit = true
            try? await notch.score.next(after: reduceMotion ? 0 : 0.5)
            withAnimation(.smooth(duration: 0.8)) { isReady = true }
        }
        .task(id: breathes) {
            // Brightens on the beat and falls until the next.
            while breathes, (try? await notch.score.next(2, after: 0.1)) != nil {
                withAnimation(.easeOut(duration: 0.18)) { glow = 1 }
                try? await Task.sleep(for: .seconds(0.2))
                withAnimation(.easeInOut(duration: 1.2)) { glow = 0.8 }
            }
            withAnimation(.smooth(duration: 0.8)) { glow = 1 }
        }
        .task(id: step) {
            onAsk(false)
            onErrand(nil)
            if step == .look { copyLook() }
            await notch.perform(step, reduceMotion: reduceMotion)
        }
        .onChange(of: notch.model.presentation) { _, presentation in
            guard step == .finish, presentation == .expanded, !hasOpened else { return }
            withAnimation(stepAnimation) { hasOpened = true }
            notch.score.play([.air, .motion, .pulse])
        }
        .onChange(of: look) { withAnimation(.smooth(duration: 0.5)) { copyLook() } }
        .onChange(of: calendar.isAllowed) { _, isAllowed in if isAllowed, step == .calendar { go(by: 1) } }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            levels.refreshPermission()
            calendar.refreshAccess()
        }
        .task(id: levels.needsPermission) { await levels.waitForPermission() }
        .onChange(of: levels.needsPermission) { _, needsPermission in
            if !needsPermission, notch.errand == .accessibility { go(by: 1) }
        }
        .task(id: notch.errand) {
            notch.score.play(notch.errand == nil ? currentLayers : [.air])
            while notch.errand == .calendar, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                calendar.refreshAccess()
            }
        }
    }

    /// Opens onto the desktop where the look is chosen.
    private var darkness: some View {
        let isOpen = step == .look
        return LinearGradient(stops: [
            .init(color: .black.opacity(isOpen ? 0 : 1), location: 0),
            .init(color: .black.opacity(isOpen ? 0.1 : 1), location: 0.2),
            .init(color: .black.opacity(isOpen ? 0.92 : 1), location: 0.42),
            .init(color: .black, location: 0.55),
        ], startPoint: .top, endPoint: .bottom)
        .animation(.smooth(duration: 1), value: isOpen)
    }

    /// Fills most of the display, so it is centered between the notch and the button.
    private var isTall: Bool { step == .choose }

    private func words(in height: CGFloat) -> some View {
        let isDone = step == .finish && hasOpened
        return VStack(spacing: 0) {
            if isTall { Spacer(minLength: 24) }
            if step == .lock {
                LockScreenPreview(lock: notch.lockScreen)
                    .frame(minHeight: 120, maxHeight: height * 0.42)
                    .padding(.top, 28)
                    .padding(.bottom, 30)
                    .entrance(0, isGlass: true)
            }
            VStack(spacing: 18) {
                Text(isDone ? "That’s it." : step.title)
                    .font(.system(size: 68, weight: .semibold))
                    .tracking(-1.6)
                    // Lit from the notch above.
                    .foregroundStyle(LinearGradient(colors: [.white, Color(white: 0.72)], startPoint: .top, endPoint: .bottom))
                    .accessibilityAddTraits(.isHeader)
                    .entrance(0)
                Text(isDone ? "Right-click the notch anytime for Settings." : step.detail)
                    .font(.system(size: 22))
                    .foregroundStyle(.white.opacity(0.65))
                    .entrance(1)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: 860)
            if step != .lock { choices.padding(.top, 40).entrance(2, isGlass: true) }
            Spacer(minLength: 24)
            buttons.padding(.bottom, 72).entrance(3, isGlass: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Part of the step, so the words before stay in place as they leave.
        .padding(.top, isTall || step == .lock ? notch.model.geometry.notchRect.height : height * 0.42)
        .id(isDone ? SetupStep.allCases.count : step.rawValue)
        .transition(wordsTransition)
    }

    private var wordsTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(
            // Each part makes its own entrance.
            insertion: .identity,
            removal: AnyTransition(.blurReplace).animation(.smooth(duration: 0.3))
        )
    }

    @ViewBuilder private var choices: some View {
        switch step {
        case .choose: ModuleTiles(registry: registry)
        case .look:
            Picker("Look", selection: lookBinding) {
                Text("Black").tag(Look.black)
                Text("Glass").tag(Look.glass)
                Text("Glass and Blur").tag(Look.blur)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.extraLarge)
            .fixedSize()
        case .login:
            if let error = loginItem.error { Text(error).foregroundStyle(.white.opacity(0.65)) }
        default: EmptyView()
        }
    }

    // MARK: Buttons

    @ViewBuilder private var buttons: some View {
        switch step {
        case .music:
            offer("Show My Music", isOn: registry[isEnabled: "media"]) {
                registry[isEnabled: "media"] = true
                go(by: 1)
            } decline: { registry[isEnabled: "media"] = false }
        case .moments:
            offer("Open for Timers", isOn: registry.showsAlerts("timer")) {
                registry.setShowsAlerts(true, id: "timer")
                go(by: 1)
            } decline: { registry.setShowsAlerts(false, id: "timer") }
        case .calendar:
            let isOn = registry[isEnabled: calendar.id] && calendar.isAllowed
            offer("Connect Calendar", isOn: isOn) {
                registry[isEnabled: calendar.id] = true
                if calendar.isAllowed { return go(by: 1) }
                if calendar.needsSettings { onErrand(.calendar) } else { onAsk(true) }
                calendar.requestAccess()
            } decline: { if isOn { registry[isEnabled: calendar.id] = false } }
        case .levels where !asksAboutBar:
            offer("Show Volume and Brightness", isOn: registry[isEnabled: levels.id]) {
                registry[isEnabled: levels.id] = true
                withAnimation(stepAnimation) { asksAboutBar = true }
            } decline: { registry[isEnabled: levels.id] = false }
        case .levels:
            // One more, only for those who want the first.
            VStack(spacing: 18) {
                hint("macOS will ask for your permission.")
                offer("Hide the macOS Bar", isOn: settings.replacesSystemLevels && !levels.needsPermission) {
                    settings.replacesSystemLevels = true
                    levels.refreshPermission()
                    guard levels.needsPermission else { return go(by: 1) }
                    onErrand(.accessibility)
                    levels.openPermissionSettings()
                } decline: { settings.replacesSystemLevels = false }
            }
        case .lock:
            if let lockScreen {
                VStack(spacing: 18) {
                    hint("Works with Apple Music and Spotify.")
                    offer("Show on the Lock Screen", isOn: lockScreen.isOn) {
                        if !lockScreen.isOn { lockScreen.turnOnQuietly() }
                        go(by: 1)
                    } decline: { if lockScreen.isOn { lockScreen.isOn = false } }
                }
            } else {
                primary("Continue") { go(by: 1) }
            }
        case .install:
            VStack(spacing: 18) {
                hint("macOS will ask if Mantle can use Finder.")
                offer("Install Apps from the Notch", isOn: settings.installsApps) {
                    settings.installsApps = true
                    onAsk(true)
                    Task {
                        _ = await askForFinder()
                        if step == .install { go(by: 1) }
                    }
                } decline: { settings.installsApps = false }
            }
        case .login:
            offer("Open at Login", isOn: loginItem.isOn) {
                if !loginItem.isOn { loginItem.isOn = true }
                if loginItem.isOn { go(by: 1) }
            } decline: { if loginItem.isOn { loginItem.isOn = false } }
        case .finish:
            if hasOpened {
                primary("Start Using Mantle", action: onFinish)
            } else {
                // For those who can’t point at it.
                Button("Finish", action: onFinish).buttonStyle(QuietButtonStyle())
            }
        default:
            primary("Continue") { go(by: 1) }
        }
    }

    private func primary(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 17, weight: .semibold)).foregroundStyle(.black).padding(.horizontal, 26).padding(.vertical, 6)
        }
        .buttonStyle(.glassProminent)
        .buttonBorderShape(.capsule)
        .controlSize(.extraLarge)
        .tint(.white)
        .keyboardShortcut(.defaultAction)
    }

    private func hint(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.system(size: 15)).foregroundStyle(.white.opacity(0.65))
            .multilineTextAlignment(.center)
            .frame(maxWidth: 640)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// The choice of a step: what it is about, or not.
    private func offer(_ title: LocalizedStringKey, isOn: Bool, accept: @escaping () -> Void, decline: @escaping () -> Void) -> some View {
        VStack(spacing: 18) {
            primary(title) {
                answered.insert(step)
                accept()
            }
            // Says what it does to something already in use.
            Button(isOn && settings.hasFinishedSetup ? "Turn Off" : "Not Now") {
                answered.insert(step)
                decline()
                go(by: 1)
            }
            .buttonStyle(QuietButtonStyle())
        }
    }

    private var corners: some View {
        HStack {
            if step != .hello { Button("Back") { go(by: -1) } }
            Spacer()
            if notch.hasMusic {
                Button { notch.isMuted.toggle() } label: {
                    Image(systemName: notch.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .frame(width: 24)
                        .contentTransition(.symbolEffect(.replace))
                }
                .help(notch.isMuted ? "Unmute" : "Mute")
                .accessibilityLabel(notch.isMuted ? "Unmute" : "Mute")
            }
            if step != .finish { Button("Skip Setup", action: onFinish) }
        }
        .buttonStyle(QuietButtonStyle())
        .padding(32)
        .frame(maxHeight: .infinity, alignment: .bottom)
    }

    private var currentLayers: Set<StageScore.Layer> {
        step == .music && notch.isPlaying || step == .finish && hasOpened ? [.air, .motion, .pulse] : step.layers
    }

    /// Whether the light moves with the pulse of the song.
    private var breathes: Bool { !reduceMotion && (step == .music ? notch.isPlaying : step.layers.contains(.pulse)) }

    private var stepAnimation: Animation { Motion.resolved(.smooth(duration: 0.6), reduceMotion: reduceMotion) }

    private func go(by offset: Int) {
        var next = step.rawValue + offset
        // Nothing to ask about a calendar that was turned off.
        if SetupStep(rawValue: next) == .calendar, !answered.contains(.calendar), !registry[isEnabled: calendar.id] { next += offset }
        // Nor about music on the lock screen without any music.
        if SetupStep(rawValue: next) == .lock, lockScreen == nil || !LockScreen.isAvailable || !registry[isEnabled: "media"] { next += offset }
        if SetupStep(rawValue: next) == .install, !registry[isEnabled: "shelf"] { next += offset }
        guard let next = SetupStep(rawValue: next) else { return }
        hasOpened = false
        asksAboutBar = false
        withAnimation(stepAnimation) { step = next }
    }

    // MARK: Look

    private enum Look { case black, glass, blur }

    private var look: Look { settings.blursBackground ? .blur : settings.progressiveBlur ? .glass : .black }

    private var lookBinding: Binding<Look> {
        Binding { look } set: {
            settings.progressiveBlur = $0 != .black
            settings.blursBackground = $0 == .blur
        }
    }

    private func copyLook() { notch.settings.progressiveBlur = settings.progressiveBlur }
}

/// Everything the notch can show, to tap on and off.
private struct ModuleTiles: View {
    @Bindable var registry: ModuleRegistry

    var body: some View {
        GlassEffectContainer(spacing: 14) {
            // Not a grid, which would leave a shorter last row on one side.
            VStack(spacing: 14) {
                ForEach(rows, id: \.first?.id) { row in
                    HStack(spacing: 14) {
                        ForEach(row, id: \.id) { tile($0, isOn: registry[isEnabled: $0.id]) }
                    }
                }
            }
        }
        .fixedSize()
    }

    private var rows: [[any NotchModule]] {
        let modules = registry.modules.filter { !$0.isOptIn }
        return stride(from: 0, to: modules.count, by: 5).map { Array(modules[$0..<min($0 + 5, modules.count)]) }
    }

    private func tile(_ module: any NotchModule, isOn: Bool) -> some View {
        Button {
            withAnimation(.smooth(duration: 0.25)) { registry[isEnabled: module.id] = !isOn }
        } label: {
            VStack(spacing: 9) {
                Image(systemName: module.symbolName).font(.system(size: 24, weight: .medium)).frame(height: 28)
                Text(module.title).font(.system(size: 13, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(isOn ? .black : .white.opacity(0.7))
            .frame(width: 132, height: 96)
            .contentShape(.rect(cornerRadius: 26))
        }
        .buttonStyle(.plain)
        .glassEffect(isOn ? .regular.tint(.white.opacity(0.92)).interactive() : .regular.interactive(), in: .rect(cornerRadius: 26, style: .continuous))
        .accessibilityLabel(Text(module.title))
        .accessibilityAddTraits(isOn ? [.isToggle, .isSelected] : .isToggle)
    }
}

/// Words that can be pressed, for everything but the main choice.
private struct QuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(.white.opacity(configuration.isPressed ? 0.9 : 0.55))
            .padding(8)
            .contentShape(.rect)
    }
}
