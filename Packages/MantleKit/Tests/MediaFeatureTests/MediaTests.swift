import Foundation
import Testing
@testable import MediaFeature

struct MediaTests {
    private let base = Date(timeIntervalSinceReferenceDate: 1000)

    @Test func positionAdvancesOnlyWhilePlaying() throws {
        var message = MediaMessage(title: "Song", isPlaying: true, duration: 100, elapsed: 10, rate: 2, timestamp: 1000)
        let playing = try #require(MediaState(message))
        #expect(playing.position(at: base + 5) == 20)
        #expect(playing.position(at: base + 500) == 100)
        message.isPlaying = false
        let paused = try #require(MediaState(message))
        #expect(paused.position(at: base + 5) == 10)
    }

    @Test func emptyMessageMeansNothingIsPlaying() throws {
        let update = try JSONDecoder().decode(MediaUpdate.self, from: Data(#"{"players":[{}]}"#.utf8))
        #expect(MediaState(try #require(update.players.first)) == nil)
    }

    @Test func joinsLinesSplitAcrossReads() {
        var buffer = LineBuffer()
        #expect(buffer.append(Data("{\"a\"".utf8)).isEmpty)
        #expect(buffer.append(Data(":1}\n{}\nrest".utf8)) == [Data("{\"a\":1}".utf8), Data("{}".utf8)])
        #expect(buffer.append(Data("\n".utf8)) == [Data("rest".utf8)])
    }
}

struct MediaLengthTests {
    @Test(arguments: [(0.4876, nil), (0, nil), (1, 1), (214, 214)] as [(Double, Double?)])
    func aMomentIsNoLength(reported: Double, expected: Double?) throws {
        let state = try #require(MediaState(MediaMessage(title: "Video", duration: reported)))
        #expect(state.duration == expected)
    }
}
