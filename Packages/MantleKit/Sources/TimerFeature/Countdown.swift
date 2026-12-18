import Foundation

/// Countdown state expressed in dates, so nothing needs to tick to stay right.
struct Countdown: Sendable, Equatable {
    enum Phase: Sendable, Equatable {
        case idle
        case running(end: Date)
        case paused(remaining: TimeInterval)
        case finished
    }

    private(set) var phase: Phase = .idle
    private(set) var duration: TimeInterval = 0

    mutating func start(_ duration: TimeInterval, now: Date) {
        guard duration > 0 else { return }
        self.duration = duration
        phase = .running(end: now.addingTimeInterval(duration))
    }

    mutating func pause(now: Date) {
        guard case .running(let end) = phase else { return }
        phase = .paused(remaining: max(0, end.timeIntervalSince(now)))
    }

    mutating func resume(now: Date) {
        guard case .paused(let remaining) = phase else { return }
        phase = .running(end: now.addingTimeInterval(remaining))
    }

    mutating func finish() {
        guard case .running = phase else { return }
        phase = .finished
    }

    mutating func reset() {
        phase = .idle
        duration = 0
    }
}
