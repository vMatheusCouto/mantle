import AppKit
import MantleCore
import Observation
import SwiftUI

@MainActor
@Observable
public final class TimerModule: NotchModule {
    public let id = "timer"
    public let title: LocalizedStringResource = "Timer"
    public let symbolName = "timer"

    private(set) var countdown = Countdown()
    private let announcement = Announcement<TimeInterval>()
    @ObservationIgnored private var completion: Task<Void, Never>?

    public init() {}

    public var compactPriority: ActivityPriority? {
        switch countdown.phase {
        case .idle: nil
        case .running, .paused: .elevated
        case .finished: .critical
        }
    }

    public var compactLeading: some View { TimerCompactIcon(phase: countdown.phase) }
    public var compactTrailing: some View { CountdownText(phase: countdown.phase) }
    public var expanded: some View { TimerPanel(module: self) }

    public var alertID: String? { announcement.value == nil ? nil : "\(announcement.count)" }
    @ViewBuilder public var alert: some View {
        if let duration = announcement.value { TimerAlert(duration: duration, module: self) }
    }

    public func start() {}
    public func stop() { reset() }

    public func begin(minutes: Int) {
        countdown.start(TimeInterval(minutes * 60), now: .now)
        scheduleCompletion()
    }

    func togglePause() {
        if case .running = countdown.phase {
            countdown.pause(now: .now)
        } else {
            countdown.resume(now: .now)
        }
        scheduleCompletion()
    }

    func repeatTimer() {
        countdown.start(countdown.duration, now: .now)
        scheduleCompletion()
    }

    public func reset() {
        countdown.reset()
        scheduleCompletion()
    }

    /// Ends the countdown early, as if its time had passed.
    public func finish() {
        countdown.finish()
        announcement.show(countdown.duration, for: .seconds(10))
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
}
