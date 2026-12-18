import Foundation
import Testing
@testable import TimerFeature

struct CountdownTests {
    private let start = Date(timeIntervalSinceReferenceDate: 0)

    @Test func pausingKeepsTheRemainingTime() {
        var countdown = Countdown()
        countdown.start(60, now: start)
        countdown.pause(now: start.addingTimeInterval(20))
        #expect(countdown.phase == .paused(remaining: 40))
        countdown.resume(now: start.addingTimeInterval(100))
        #expect(countdown.phase == .running(end: start.addingTimeInterval(140)))
    }

    @Test func finishingOnlyAppliesWhileRunning() {
        var countdown = Countdown()
        countdown.finish()
        #expect(countdown.phase == .idle)
        countdown.start(1, now: start)
        countdown.finish()
        #expect(countdown.phase == .finished)
    }

    @Test func reportsProgress() {
        var countdown = Countdown()
        countdown.start(100, now: start)
        #expect(countdown.progress(at: start.addingTimeInterval(25)) == 0.25)
        countdown.pause(now: start.addingTimeInterval(50))
        #expect(countdown.progress(at: start.addingTimeInterval(90)) == 0.5)
        #expect(Countdown().progress(at: start) == 0)
    }

    @Test func ignoresEmptyDurations() {
        var countdown = Countdown()
        countdown.start(0, now: start)
        #expect(countdown.phase == .idle)
    }
}

@MainActor
struct TimerModuleTests {
    @Test func claimsTheNotchOnlyWhileInUse() {
        let module = TimerModule()
        #expect(module.compactPriority == nil)
        module.begin(minutes: 5)
        #expect(module.compactPriority == .elevated)
        module.togglePause()
        #expect(module.compactPriority == .elevated)
        module.reset()
        #expect(module.compactPriority == nil)
    }
}
