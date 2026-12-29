import AppKit
import MantleCore
import MantleDesign
import Observation
import SwiftUI

/// Shows volume and brightness beside the notch as they change, and can take
/// over from the system's own indicator.
@MainActor
@Observable
public final class LevelsModule: NotchModule {
    public let id = "levels"
    public let title: LocalizedStringResource = "Volume and Brightness"
    public let symbolName = "speaker.wave.2"
    public let hasPanel = false
    public let isOptIn = true
    static let displayTime: Duration = .seconds(1.5)

    private(set) var level: Level?
    /// Where the bar starts as it appears, so the first press moves it too.
    private(set) var startValue: Double?
    /// Whether the system still has to allow taking the keys.
    public private(set) var needsPermission = false
    /// Answers whether a closed notch is there to show a level. Otherwise the
    /// system shows its own.
    @ObservationIgnored public var canShow: () -> Bool = { true }

    @ObservationIgnored private let settings: MantleSettings
    @ObservationIgnored private let volume = VolumeControl()
    @ObservationIgnored private let brightness = BrightnessControl()
    @ObservationIgnored private lazy var keys = LevelKeyTap { [weak self] in self?.press($0, $1) ?? false }
    @ObservationIgnored private var known: [Level.Kind: Double] = [:]
    @ObservationIgnored private var taken: Set<LevelKey.Action> = []
    @ObservationIgnored private var expiry: Task<Void, Never>?
    @ObservationIgnored private var isStarted = false

    public init(settings: MantleSettings) { self.settings = settings }

    public var compactPriority: ActivityPriority? { level == nil ? nil : .immediate }
    public var compactLeading: some View { LevelIcon(level: level) }
    public var compactTrailing: some View { LevelBar(level: level, start: startValue).id(level?.kind) }
    public var expanded: some View { EmptyView() }

    public func start() {
        guard !isStarted else { return }
        isStarted = true
        volume.start { [weak self] in self?.show($0) }
        brightness.start { [weak self] in self?.show($0) }
        known[.volume] = volume.current?.shown
        known[.brightness] = NSScreen.pointed?.levelDisplayID.flatMap(brightness.current)
        observeSettings()
    }

    public func stop() {
        isStarted = false
        volume.stop()
        brightness.stop()
        keys.stop()
        taken = []
        needsPermission = false
        expiry?.cancel()
        level = nil
    }

    public func openPermissionSettings() {
        // Adds Mantle to the list, so there is only a switch to turn on.
        LevelKeyTap.requestAccess()
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else { return }
        NSWorkspace.shared.open(url)
    }

    /// Finishes by itself as soon as the switch in System Settings is on.
    public func waitForPermission() async {
        while needsPermission, !Task.isCancelled {
            try? await Task.sleep(for: .seconds(1))
            refreshPermission()
        }
    }

    /// The system posts nothing reliable when the permission changes.
    public func refreshPermission() {
        guard isStarted, settings.replacesSystemLevels else {
            keys.stop()
            needsPermission = false
            return
        }
        if LevelKeyTap.isAllowed { keys.start() } else { keys.stop() }
        needsPermission = !keys.isRunning
    }

    private func observeSettings() {
        withObservationTracking { _ = settings.replacesSystemLevels } onChange: { [weak self] in
            Task { @MainActor in
                guard let self, self.isStarted else { return }
                self.observeSettings()
            }
        }
        refreshPermission()
    }

    /// Shows a volume without changing it.
    public func demonstrate(_ volume: Double) { show(Level(kind: .volume, value: volume)) }

    func show(_ level: Level) {
        if level.kind != self.level?.kind { startValue = known[level.kind] }
        known[level.kind] = level.shown
        if level != self.level { self.level = level }
        expiry?.cancel()
        expiry = Task { [weak self] in
            try? await Task.sleep(for: Self.displayTime)
            guard !Task.isCancelled else { return }
            self?.level = nil
        }
    }

    /// - Returns: Whether the key was used, so the system never sees it.
    private func press(_ key: LevelKey, _ modifiers: NSEvent.ModifierFlags) -> Bool {
        // A key belongs to whoever got its first press until it comes up.
        guard key.isDown else { return taken.remove(key.action) != nil }
        if key.isRepeat, !taken.contains(key.action) { return false }
        let isFine = modifiers.isSuperset(of: [.option, .shift])
        // Other combinations open System Settings or play a sound.
        guard isFine || modifiers.isDisjoint(with: [.option, .shift, .control, .command]) else { return false }
        guard canShow(), change(with: key, isFine: isFine) else {
            taken.remove(key.action)
            return false
        }
        taken.insert(key.action)
        return true
    }

    private func change(with key: LevelKey, isFine: Bool) -> Bool {
        switch key.action {
        case .volumeUp, .volumeDown, .mute:
            guard var level = volume.current else { return false }
            if key.action == .mute {
                // Holding the key must not flicker.
                if key.isRepeat { return true }
                level.isMuted.toggle()
            } else {
                level.value = Level.step(from: level.value, up: key.action == .volumeUp, isFine: isFine)
                level.isMuted = false
            }
            guard volume.set(level) else { return false }
            show(level)
        case .brightnessUp, .brightnessDown:
            guard let display = NSScreen.pointed?.levelDisplayID, let value = brightness.current(of: display) else { return false }
            let new = Level.step(from: value, up: key.action == .brightnessUp, isFine: isFine)
            guard brightness.set(new, of: display) else { return false }
            show(Level(kind: .brightness, value: new))
        }
        return true
    }
}

struct LevelIcon: View {
    let level: Level?

    var body: some View {
        if let level {
            Group {
                switch level.kind {
                case .volume where level.shown == 0:
                    Image(systemName: "speaker.slash.fill").accessibilityLabel("Muted")
                case .volume:
                    SpeakerWaves(value: level.value).accessibilityElement().accessibilityLabel("Volume")
                case .brightness:
                    Image(systemName: level.value < 0.5 ? "sun.min.fill" : "sun.max.fill").accessibilityLabel("Brightness")
                }
            }
            .contentTransition(.symbolEffect(.replace))
            // Keeps the notch still while the symbol changes.
            .frame(width: 24, alignment: .leading)
        }
    }
}

/// A speaker with as many waves as it is loud. Drawing a symbol again takes
/// longer than a frame, so all of them are ready and only fade.
private struct SpeakerWaves: View {
    let value: Double

    var body: some View {
        let waves = min(max(Int((value * 3).rounded(.up)), 1), 3)
        ZStack(alignment: .leading) {
            Image(systemName: "speaker.wave.3.fill").opacity(0.3)
            ForEach(1...3, id: \.self) { count in
                Image(systemName: "speaker.wave.\(count).fill").opacity(count == waves ? 1 : 0)
            }
        }
        .animation(.smooth(duration: 0.2), value: waves)
    }
}

struct LevelBar: View {
    static let width: CGFloat = 64
    let level: Level?
    /// The value before the change that made the bar appear.
    var start: Double?
    @State private var isShown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let level {
            let value = isShown ? level.shown : start ?? level.shown
            LevelTrack(value: value)
                .frame(width: Self.width)
                // A spring keeps its speed when the next press arrives early.
                .animation(Motion.resolved(.smooth(duration: 0.3), reduceMotion: reduceMotion), value: value)
                .onAppear { isShown = true }
                .accessibilityValue(Text(level.shown, format: .percent.precision(.fractionLength(0))))
        }
    }
}

/// Drawn, because a system gauge follows with a slow animation of its own that
/// starts over at every change, and falls behind a held key.
private struct LevelTrack: View {
    let value: Double
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Capsule()
            .fill(.white.opacity(contrast == .increased ? 0.4 : 0.2))
            .overlay {
                GeometryReader { proxy in
                    Rectangle().fill(.white).frame(width: proxy.size.width * min(max(value, 0), 1))
                }
            }
            .clipShape(.capsule)
            .frame(height: 7)
    }
}
