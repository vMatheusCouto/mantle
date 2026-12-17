import Foundation
import Testing
@testable import MantleSDK

struct ActivityTests {
    @Test func roundTripsThroughJSON() throws {
        let activity = Activity(
            id: "build",
            title: "Building",
            symbolName: "hammer",
            progress: .determinate(0.4),
            priority: .high
        )
        let data = try JSONEncoder().encode(activity)
        #expect(try JSONDecoder().decode(Activity.self, from: data) == activity)
    }
}
