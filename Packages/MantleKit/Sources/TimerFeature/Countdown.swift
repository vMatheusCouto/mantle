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

    /// Fraction of the time that has passed.
    func progress(at now: Date) -> Double {
        guard duration > 0 else { return 0 }
        return switch phase {
        case .idle: 0
        case .running(let end): 1 - min(max(end.timeIntervalSince(now) / duration, 0), 1)
        case .paused(let remaining): 1 - remaining / duration
        case .finished: 1
        }
    }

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
