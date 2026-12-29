import AppKit
import MantleCore
import Observation
import SwiftUI

@MainActor
@Observable
public final class TimerModule: NotchModule, KeyboardNavigable {
    enum News: Sendable, Equatable {
        case done(TimeInterval)
        case rest(minutes: Int)
        case focus(round: Int)
    }

    public let id = "timer"
    public let title: LocalizedStringResource = "Timer"
    public let symbolName = "timer"

    private(set) var countdown = Countdown()
    /// Nil while a plain timer runs.
    private(set) var focus: FocusSession?
    /// What was typed so far. Nil unless a time is being typed.
    private(set) var typed: String?
    /// Asks for the keyboard, and gives it back.
    @ObservationIgnored public var onTyping: (Bool) -> Void = { _ in }
    @ObservationIgnored private let settings: MantleSettings?
    private let announcement = Announcement<News>()
    @ObservationIgnored private var completion: Task<Void, Never>?

    public init(settings: MantleSettings? = nil) { self.settings = settings }

    public var compactPriority: ActivityPriority? {
        switch countdown.phase {
        case .idle: nil
        case .running, .paused: .elevated
        case .finished: .critical
        }
    }

    public var compactLeading: some View { TimerCompactIcon(phase: countdown.phase, focus: focus) }
    public var compactTrailing: some View { CountdownText(phase: countdown.phase, tint: focus.tint) }
    public var expanded: some View { TimerPanel(module: self) }

    public var alertID: String? { announcement.value == nil ? nil : "\(announcement.count)" }
    @ViewBuilder public var alert: some View {
        if let news = announcement.value { TimerAlert(news: news, module: self) }
    }

    public func start() {}
    public func stop() { reset() }

    public func begin(minutes: Int) { begin(seconds: TimeInterval(minutes * 60)) }

    func begin(seconds: TimeInterval) {
        focus = nil
        countdown.start(seconds, now: .now)
        scheduleCompletion()
    }

    func beginFocus() {
        focus = FocusSession()
        startPeriod()
    }

    /// Starts the round or the break that is next.
    func startPeriod() {
        guard let focus else { return }
        countdown.start(TimeInterval(minutes(of: focus) * 60), now: .now)
        scheduleCompletion()
    }

    /// Goes on without waiting for the time to pass.
    func skipPeriod() {
        focus?.advance()
        startPeriod()
    }

    private func minutes(of focus: FocusSession) -> Int {
        focus.minutes(focus: settings?.focusMinutes ?? 25, rest: settings?.breakMinutes ?? 5)
    }

    func togglePause() {
        switch countdown.phase {
        case .running: countdown.pause(now: .now)
        case .finished: return startPeriod()
        case .paused, .idle: countdown.resume(now: .now)
        }
        scheduleCompletion()
    }

    func repeatTimer() {
        countdown.start(countdown.duration, now: .now)
        scheduleCompletion()
    }

    public func reset() {
        focus = nil
        countdown.reset()
        scheduleCompletion()
    }

    /// Ends the countdown early, as if its time had passed.
    public func finish() {
        guard var next = focus else {
            countdown.finish()
            return announcement.show(.done(countdown.duration), for: .seconds(10))
        }
        next.advance()
        focus = next
        if next.isBreak {
            // A break starts by itself, and work waits until the person is back.
            startPeriod()
            announcement.show(.rest(minutes: minutes(of: next)), for: .seconds(10))
        } else {
            countdown.finish()
            announcement.show(.focus(round: next.round), for: .seconds(10))
        }
    }

    /// One wakeup at the end date. The countdown itself is drawn by the system.
    private func scheduleCompletion() {
        completion?.cancel()
        completion = nil
        announcement.end()
        guard case .running(let end) = countdown.phase else { return }
        completion = Task { [weak self] in
            // Continuous time keeps counting while the Mac sleeps.
            try? await Task.sleep(for: .seconds(end.timeIntervalSinceNow), clock: .continuous)
            guard !Task.isCancelled, let self else { return }
            self.finish()
            NSSound(named: "Glass")?.play()
        }
    }

    // MARK: Typing

    var typedDuration: TimeInterval? { typed.flatMap(TimeEntry.duration) }

    func beginTyping() {
        typed = ""
        onTyping(true)
    }

    func endTyping() {
        typed = nil
        onTyping(false)
    }

    func startTyped() {
        guard let typedDuration else { return }
        begin(seconds: typedDuration)
        endTyping()
    }

    public func setKeyboardActive(_ isActive: Bool) { typed = isActive ? "" : nil }

    public func handle(_ key: NotchKey) -> Bool {
        switch key {
        case .text(let text): typed = TimeEntry.adding(text, to: typed ?? "")
        case .delete: typed = typed.map { String($0.dropLast()) }
        case .confirm:
            guard let typedDuration else { return false }
            begin(seconds: typedDuration)
            return true
        case .up, .down, .left, .right: break
        }
        return false
    }
}
