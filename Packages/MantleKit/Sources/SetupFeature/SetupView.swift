import CalendarFeature
import MantleCore
import MantleDesign
import MantleWindow
import StatusFeature
import SwiftUI

enum SetupStep: Int, CaseIterable {
    case hello, music, moments, choose, look, calendar, levels, login, finish

    var title: LocalizedStringKey {
        switch self {
        case .hello: "Meet your notch."
        case .music: "Your music, always close."
        case .moments: "It speaks up when it matters."
        case .choose: "Make it yours."
        case .look: "Pick your look."
        case .calendar: "Never miss what’s next."
        case .levels: "Volume and brightness, too."
        case .login: "Always there."
        case .finish: "Now you try."
        }
    }

    var detail: LocalizedStringKey {
        switch self {
        case .hello: "Music, timers, calls and files, right where you’re looking."
        case .music: "See what’s playing, and control it from any app."
        case .moments: "A timer ends, and the notch opens for a moment. Then it gets out of the way."
        case .choose: "Choose what the notch shows. You can change this anytime."
        case .look: "That’s your own desktop behind it."
        case .calendar: "See your next event and join with one click. Your events never leave this Mac."
        case .levels: "A small bar in the notch as you change them."
        case .login: "Have the notch ready every time you start your Mac."
        case .finish: "Move the pointer up to the notch."
        }
    }

    /// Of the light: middle, left and right.
    var colors: [Color] {
        switch self {
        case .hello, .finish: [.indigo, .cyan, .pink]
        case .music: [.orange, .pink, .orange]
        case .moments: [.orange, .red, .orange]
        case .choose, .look: [.blue, .teal, .indigo]
        case .calendar: [.red, .pink, .orange]
        case .levels: [.cyan, .blue, .mint]
        case .login: [.green, .mint, .blue]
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
    let notch: StageNotch
    /// Whether macOS is asking for something, so its window needs the room.
    let onAsk: (Bool) -> Void
    let onFinish: () -> Void
    @State private var step: SetupStep
    @State private var isLit = false
    @State private var isReady = false
    @State private var hasOpened = false
    @State private var loginItem = LoginItem()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        settings: MantleSettings, registry: ModuleRegistry, calendar: CalendarModule, levels: LevelsModule,
        notch: StageNotch, step: SetupStep = .hello,
        onAsk: @escaping (Bool) -> Void = { _ in }, onFinish: @escaping () -> Void
    ) {
        self.settings = settings
        self.registry = registry
        self.calendar = calendar
        self.levels = levels
        self.notch = notch
        self.onAsk = onAsk
        self.onFinish = onFinish
        _step = State(initialValue: step)
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .top) {
                darkness
                if step == .look, settings.blursBackground {
                    NotchBackdrop(strength: settings.backgroundBlurStrength).transition(.opacity)
                }
                StageLight(colors: step.colors, model: notch.model, isLit: isLit && step != .look)
                StageNotchView(notch: notch)
                if isReady {
                    words
                        .padding(.top, proxy.size.height * 0.42)
                        .transition(.opacity)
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
            // Darkness first, then light, then words.
            try? await Task.sleep(for: .seconds(0.7))
            isLit = true
            try? await Task.sleep(for: .seconds(reduceMotion ? 0.2 : 1.3))
            withAnimation(.smooth(duration: 0.8)) { isReady = true }
        }
        .task(id: step) {
            onAsk(false)
            if step == .look { copyLook() }
            await notch.perform(step, reduceMotion: reduceMotion)
        }
        .onChange(of: notch.model.presentation) { _, presentation in
            guard step == .finish, presentation == .expanded, !hasOpened else { return }
            withAnimation(stepAnimation) { hasOpened = true }
        }
        .onChange(of: look) { withAnimation(.smooth(duration: 0.5)) { copyLook() } }
        .onChange(of: calendar.isAllowed) { _, isAllowed in if isAllowed, step == .calendar { go(by: 1) } }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            levels.refreshPermission()
            calendar.refreshAccess()
        }
        .task(id: levels.needsPermission) { await levels.waitForPermission() }
        .onChange(of: levels.needsPermission) { _, needsPermission in if !needsPermission { onAsk(false) } }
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

    private var words: some View {
        let isDone = step == .finish && hasOpened
        return VStack(spacing: 0) {
            VStack(spacing: 18) {
                Text(isDone ? "That’s it." : step.title)
                    .font(.system(size: 68, weight: .semibold))
                    .tracking(-1.6)
                    .foregroundStyle(.white)
                    .accessibilityAddTraits(.isHeader)
                Text(isDone ? "Right-click the notch anytime for Settings." : step.detail)
                    .font(.system(size: 22))
                    .foregroundStyle(.white.opacity(0.65))
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: 860)
            choices.padding(.top, 40)
            Spacer(minLength: 24)
            buttons.padding(.bottom, 72)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .id(isDone ? SetupStep.allCases.count : step.rawValue)
        .transition(wordsTransition)
    }

    private var wordsTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(
            insertion: AnyTransition(.blurReplace).animation(.smooth(duration: 0.7).delay(0.25)),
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
        case .calendar where registry[isEnabled: calendar.id] && !calendar.isAllowed:
            offer("Connect Calendar") {
                onAsk(true)
                calendar.requestAccess()
            }
        case .levels where !registry[isEnabled: levels.id]:
            offer("Turn On") { withAnimation(stepAnimation) { registry[isEnabled: levels.id] = true } }
        case .levels where !settings.replacesSystemLevels || levels.needsPermission:
            // One more, only for those who want the first.
            VStack(spacing: 18) {
                Text("Want to see only this bar? macOS will ask you to turn on Mantle under Accessibility.")
                    .font(.system(size: 15)).foregroundStyle(.white.opacity(0.65))
                offer("Hide the macOS Bar") {
                    settings.replacesSystemLevels = true
                    levels.refreshPermission()
                    if levels.needsPermission {
                        onAsk(true)
                        levels.openPermissionSettings()
                    }
                } decline: {
                    settings.replacesSystemLevels = false
                }
            }
        case .login where !loginItem.isOn:
            offer("Open at Login") {
                loginItem.isOn = true
                if loginItem.isOn { go(by: 1) }
            }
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

    private func offer(_ title: LocalizedStringKey, accept: @escaping () -> Void, decline: @escaping () -> Void = {}) -> some View {
        VStack(spacing: 18) {
            primary(title, action: accept)
            Button("Not Now") {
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
            if step != .finish { Button("Skip Setup", action: onFinish) }
        }
        .buttonStyle(QuietButtonStyle())
        .padding(32)
        .frame(maxHeight: .infinity, alignment: .bottom)
    }

    private var stepAnimation: Animation { Motion.resolved(.smooth(duration: 0.6), reduceMotion: reduceMotion) }

    private func go(by offset: Int) {
        var next = step.rawValue + offset
        // Nothing to ask about a calendar that was turned off.
        if SetupStep(rawValue: next) == .calendar, !registry[isEnabled: calendar.id] { next += offset }
        guard let next = SetupStep(rawValue: next) else { return }
        hasOpened = false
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
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(132), spacing: 14), count: 5), spacing: 14) {
                ForEach(registry.modules.filter { !$0.isOptIn }, id: \.id) { module in
                    tile(module, isOn: registry[isEnabled: module.id])
                }
            }
        }
        .fixedSize()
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
