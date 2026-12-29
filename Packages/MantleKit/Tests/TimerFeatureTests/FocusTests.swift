import Foundation
import MantleCore
import Testing
@testable import TimerFeature

struct TimeEntryTests {
    @Test(arguments: [
        ("25", 1500), ("25m", 1500), ("1h30", 5400), ("1h 30m", 5400), ("90s", 90), ("1:30", 90), ("1:00:00", 3600),
        ("1.5h", 5400), ("1,5h", 5400), ("2m30", 150), ("24h", 86400),
    ] as [(String, TimeInterval)])
    func reads(text: String, seconds: TimeInterval) { #expect(TimeEntry.duration(from: text) == seconds) }

    @Test(arguments: ["", "0", "m", "h30", "1m2h", "5m5m", "1:2:3:4", ":", "1:", "25h", "1..5h"])
    func refuses(text: String) { #expect(TimeEntry.duration(from: text) == nil) }

    @Test func leavesOutWhatIsNoTime() {
        #expect(TimeEntry.adding("25 Min", to: "") == "25 m")
        #expect(TimeEntry.adding("x", to: "1h") == "1h")
    }
}

@MainActor
struct FocusTests {
    @Test func alternatesWorkAndBreaks() throws {
        let settings = MantleSettings(defaults: try #require(UserDefaults(suiteName: "mantle.tests.\(UUID().uuidString)")))
        settings.focusMinutes = 45
        settings.breakMinutes = 10
        let timer = TimerModule(settings: settings)
        timer.beginFocus()
        for round in 1...FocusSession.rounds {
            #expect(timer.focus?.round == round && timer.countdown.duration == 45 * 60)
            timer.finish()
            // The break starts by itself.
            #expect(timer.focus?.isBreak == true && timer.countdown.phase != .finished)
            #expect(timer.countdown.duration == (round == FocusSession.rounds ? 30 : 10) * 60)
            timer.finish()
            // Work waits.
            #expect(timer.countdown.phase == .finished && timer.alertID != nil)
            timer.startPeriod()
        }
        #expect(timer.focus?.round == 1)
        timer.begin(minutes: 5)
        #expect(timer.focus == nil)
        timer.finish()
        #expect(timer.countdown.phase == .finished)
    }

    @Test func typesATime() {
        let timer = TimerModule()
        timer.onTyping = { [unowned timer] in timer.setKeyboardActive($0) }
        timer.beginTyping()
        #expect(!timer.handle(.confirm))
        for key in ["1", "h", "3", "3"] { #expect(!timer.handle(.text(key))) }
        #expect(!timer.handle(.delete))
        #expect(timer.typed == "1h3" && timer.typedDuration == 3780)
        #expect(!timer.handle(.text("0")))
        #expect(timer.handle(.confirm))
        #expect(timer.countdown.duration == 5400)
        timer.endTyping()
        #expect(timer.typed == nil)
    }
}
