import Testing
@testable import StatusFeature

struct LevelTests {
    @Test func stepsMatchTheSystem() {
        #expect(Level.step(from: 0.5, up: true, isFine: false) == 0.5625)
        #expect(Level.step(from: 0.5, up: false, isFine: false) == 0.4375)
        #expect(Level.step(from: 0.5, up: true, isFine: true) == 0.515625)
        // From between two steps it lands on the next one.
        #expect(Level.step(from: 0.52, up: true, isFine: false) == 0.5625)
        #expect(Level.step(from: 0.52, up: false, isFine: false) == 0.5)
        // Hardware reads back slightly off.
        #expect(Level.step(from: 0.9374999, up: true, isFine: false) == 1)
        #expect(Level.step(from: 0.4375001, up: false, isFine: false) == 0.375)
    }

    @Test func stepsStayInRange() {
        #expect(Level.step(from: 1, up: true, isFine: false) == 1)
        #expect(Level.step(from: 0, up: false, isFine: true) == 0)
    }

    @Test func readsSpecialKeys() throws {
        let press = try #require(LevelKey(data: 0x0002_0A00))
        #expect(press.action == .brightnessUp && press.isDown && !press.isRepeat)
        #expect(try #require(LevelKey(data: 0x0000_0A01)).isRepeat)
        #expect(try !#require(LevelKey(data: 0x0007_0B00)).isDown)
        // Play and pause belongs to the player.
        #expect(LevelKey(data: 0x0010_0A00) == nil)
    }

    @Test func mutedSoundShowsEmpty() {
        #expect(Level(kind: .volume, value: 0.6, isMuted: true).shown == 0)
    }
}
