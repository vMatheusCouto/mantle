import Testing
@testable import StatusFeature

struct StatusEventTests {
    private func battery(_ level: Int, pluggedIn: Bool = false) -> BatteryState {
        BatteryState(level: level, isPluggedIn: pluggedIn, isCharging: pluggedIn)
    }

    @Test func announcesPowerChanges() {
        #expect(StatusEvent(from: battery(50), to: battery(50, pluggedIn: true)) == .pluggedIn(level: 50))
        #expect(StatusEvent(from: battery(50, pluggedIn: true), to: battery(50)) == .unplugged(level: 50))
    }

    @Test func announcesLowBatteryOncePerThreshold() {
        #expect(StatusEvent(from: battery(21), to: battery(20)) == .lowBattery(level: 20))
        #expect(StatusEvent(from: battery(20), to: battery(19)) == nil)
        #expect(StatusEvent(from: battery(12), to: battery(9)) == .lowBattery(level: 9))
        #expect(StatusEvent(from: battery(80), to: battery(79)) == nil)
    }
}
