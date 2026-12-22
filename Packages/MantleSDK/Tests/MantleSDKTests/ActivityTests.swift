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
            priority: .high,
            opensNotch: true
        )
        let data = try JSONEncoder().encode(activity)
        #expect(try JSONDecoder().decode(Activity.self, from: data) == activity)
    }

    @Test func readsActivitiesFromEarlierVersions() throws {
        let data = Data(#"{"id":"a","title":"Build","symbolName":"hammer","priority":50}"#.utf8)
        #expect(try JSONDecoder().decode(Activity.self, from: data) == Activity(id: "a", title: "Build", symbolName: "hammer"))
    }
}
