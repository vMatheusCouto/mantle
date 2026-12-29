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
    private let media: MediaModule
    /// The real one, with the song of the setup.
    let lockScreen: LockScreen
    private let timer = TimerModule()
    private let calendar = CalendarModule()
    private let levels: LevelsModule
    /// Everything on the stage moves to it.
    let score: StageScore
    let hasMusic: Bool
    var isMuted = false { didSet { score.isMuted = isMuted } }
    /// Set while someone is in System Settings for the setup.
    var errand: Errand?
    /// Whether the song has brought its light to the stage.
    private(set) var isPlaying = false
    private static let cover = Bundle.module.url(forResource: "cover", withExtension: "jpg").flatMap { try? Data(contentsOf: $0) }

    /// - Parameter playsMusic: Whether the song is heard, not only shown.
    init(geometry: NotchGeometry, playsMusic: Bool = false) {
        media = .sample()
        lockScreen = .sample(media: media, lyrics: Self.lyrics)
        hasMusic = playsMusic
        score = StageScore(isHeard: playsMusic)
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
        rest(for: step)
        do {
            switch step {
            case .hello, .choose, .login:
                break
            case .music:
                // The song answers the button, and brings the first color.
                showSong()
                isPlaying = true
                score.play([.air, .motion, .pulse])
                model.setHasActivity(true)
                try await score.next(2, after: 1.5)
                model.open()
            case .moments:
                try await score.next(after: 0.4)
                while true {
                    timer.begin(minutes: 5)
                    timer.finish()
                    model.setHasAlert(true)
                    try await score.next(after: reduceMotion ? 3600 : 4.2)
                    model.setHasAlert(false)
                    try await score.next(after: 1.2)
                    timer.reset()
                }
            case .look:
                model.setHasActivity(true)
                model.open()
            case .calendar:
                try await score.next(after: 0.4)
                while true {
                    calendar.demonstrate()
                    model.setHasAlert(true)
                    try await score.next(after: reduceMotion ? 3600 : 4.2)
                    model.setHasAlert(false)
                    try await score.next(after: 1.2)
                }
            case .levels:
                var value = 0.5, isRising = true
                try await score.next(after: 0.4)
                levels.demonstrate(value)
                model.setHasActivity(true)
                while true {
                    try await score.next()
                    if !reduceMotion {
                        value += isRising ? 0.125 : -0.125
                        if value > 0.9 || value < 0.3 { isRising.toggle() }
                    }
                    levels.demonstrate(value)
                    // The bar means what it says.
                    score.level = Float(value)
                }
            case .lock:
                // From the start again when the song is over.
                while true {
                    try await Task.sleep(for: .seconds(192 - max(score.time, 0).truncatingRemainder(dividingBy: 192) + 0.05))
                    showSong()
                }
            case .finish:
                settings.opensOnHover = true
                model.setHasActivity(true)
            }
        } catch {
            // The next step starts from rest.
        }
    }

    private func rest(for step: SetupStep) {
        settings.opensOnHover = false
        // Glass would bend the glow behind it into colors of its own.
        if step != .look { settings.progressiveBlur = false }
        score.level = 1
        score.play(step.layers)
        isPlaying = step != .hello && step != .music
        if isPlaying { showSong() }
        registry.select("media")
        model.setHasAlert(false)
        if step != .look {
            model.close()
            model.setHasActivity(false)
        }
        timer.reset()
        levels.stop()
    }

    /// Each line starts with a bar, and all of them again every eight.
    private static let lyrics: String = {
        let lines = [
            (0, "The light comes down slowly"), (3, "and it stays for a while"), (6, "Blue hour, hold me here"),
            (12, "The city hums below us"), (15, "and nobody turns on the light"), (18, "Blue hour, don’t let go"),
        ]
        return (0..<8).flatMap { verse in
            lines.map { start, text in
                let time = verse * 24 + start
                return "[\(time / 60):\(String(format: "%02d", time % 60)).00] \(text)"
            }
        }.joined(separator: "\n")
    }()

    /// The song that plays, at the place it is at.
    private func showSong() {
        media.demonstrate(
            title: String(localized: "Blue Hour"), artist: "Mantle", cover: Self.cover,
            elapsed: max(score.time, 0).truncatingRemainder(dividingBy: 192), duration: 192
        )
    }

    /// - Parameter point: From the top center of the notch.
    func pointerMoved(to point: CGPoint?) {
        let size = model.hoverSize
        // Until it is someone’s turn, the scene alone opens and closes it.
        let isInside = settings.opensOnHover && point.map { abs($0.x) <= size.width / 2 && $0.y <= size.height } ?? false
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
