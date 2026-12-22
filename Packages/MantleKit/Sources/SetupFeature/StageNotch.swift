import CalendarFeature
import MantleCore
import MantleWindow
import MediaFeature
import StatusFeature
import SwiftUI
import TimerFeature

/// The notch that performs in the setup. It is the real one with sample
/// modules, in the place of the real one, so it can never differ from the app.
@MainActor
@Observable
final class StageNotch {
    let model: NotchModel
    let registry: ModuleRegistry
    let settings: MantleSettings
    private let media = MediaModule.sample()
    private let timer = TimerModule()
    private let calendar = CalendarModule()
    private let levels: LevelsModule

    init(geometry: NotchGeometry) {
        // Its own settings, emptied each time, so performing saves nothing.
        let name = "setup-preview"
        let defaults = UserDefaults(suiteName: name) ?? .standard
        defaults.removePersistentDomain(forName: name)
        settings = MantleSettings(defaults: defaults)
        settings.opensOnHover = false
        settings.playsHaptics = false
        settings.progressiveBlur = true
        settings.optedInModuleIDs = ["levels"]
        levels = LevelsModule(settings: settings)
        registry = ModuleRegistry(modules: [media, timer, calendar, levels], settings: settings)
        model = NotchModel(geometry: geometry, settings: settings)
        model.adopt(media)
    }

    /// Plays the scene of a step until it is cancelled.
    func perform(_ step: SetupStep, reduceMotion: Bool) async {
        rest(keepsOpen: step == .look)
        do {
            switch step {
            case .hello, .choose, .login:
                break
            case .music:
                model.setHasActivity(true)
                try await pause(1.2)
                model.open()
            case .moments:
                try await pause(0.7)
                while true {
                    timer.begin(minutes: 5)
                    timer.finish()
                    model.setHasAlert(true)
                    try await pause(reduceMotion ? 3600 : 4)
                    model.setHasAlert(false)
                    try await pause(1.5)
                    timer.reset()
                }
            case .look:
                model.setHasActivity(true)
                model.open()
            case .calendar:
                try await pause(0.7)
                while true {
                    calendar.demonstrate()
                    model.setHasAlert(true)
                    try await pause(reduceMotion ? 3600 : 5)
                    model.setHasAlert(false)
                    try await pause(1.5)
                }
            case .levels:
                try await pause(0.6)
                var value = 0.35, isRising = true
                levels.demonstrate(value)
                model.setHasActivity(true)
                while true {
                    try await pause(reduceMotion ? 1 : 0.45)
                    if !reduceMotion {
                        value += isRising ? 0.0625 : -0.0625
                        if value > 0.85 || value < 0.3 { isRising.toggle() }
                    }
                    levels.demonstrate(value)
                }
            case .finish:
                settings.opensOnHover = true
                model.setHasActivity(true)
            }
        } catch {
            // The next step starts from rest.
        }
    }

    private func rest(keepsOpen: Bool) {
        settings.opensOnHover = false
        registry.select("media")
        model.setHasAlert(false)
        if !keepsOpen {
            model.close()
            model.setHasActivity(false)
        }
        timer.reset()
        levels.stop()
    }

    private func pause(_ seconds: Double) async throws { try await Task.sleep(for: .seconds(seconds)) }

    /// - Parameter point: From the top center of the notch.
    func pointerMoved(to point: CGPoint?) {
        let size = model.hoverSize
        let isInside = point.map { abs($0.x) <= size.width / 2 && $0.y <= size.height } ?? false
        guard isInside != model.isPointerInside else { return }
        if isInside { model.pointerEntered() } else { model.pointerExited() }
    }
}

struct StageNotchView: View {
    let notch: StageNotch

    var body: some View {
        NotchSurface(model: notch.model) {
            CompactActivityView(registry: notch.registry, model: notch.model)
        } alert: {
            AlertView(registry: notch.registry)
        } expanded: {
            ExpandedPanelView(registry: notch.registry)
        } tabBar: {
            ModuleTabBar(registry: notch.registry)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
