import Foundation
import MantleSDK
import Testing
@testable import ActivityFeature

struct ActivityStoreTests {
    private let now = Date(timeIntervalSinceReferenceDate: 0)
    private func activity(_ id: String, priority: Activity.Priority = .normal) -> Activity {
        Activity(id: id, title: id, symbolName: "hammer", priority: priority)
    }

    @Test func updatesInPlaceAndKeepsSourcesApart() throws {
        var store = ActivityStore()
        try store.publish(activity("a"), source: "one", now: now)
        try store.publish(activity("a"), source: "one", now: now)
        try store.publish(activity("a"), source: "two", now: now)
        #expect(store.items.count == 2)
        store.end(.init(source: "two", activity: "a"))
        #expect(store.items.map(\.source) == ["one"])
    }

    @Test func boundsUntrustedContent() throws {
        var store = ActivityStore()
        var bad = Activity(id: "a", title: String(repeating: "x", count: 5000) + "\n", symbolName: "no.such.symbol")
        bad.progress = .determinate(7)
        bad.staleAfter = .infinity
        try store.publish(bad, source: "s", now: now)
        let item = try #require(store.items.first)
        #expect(item.activity.title.count == 120)
        #expect(item.activity.symbolName == "app.badge")
        #expect(item.activity.progress == .determinate(1))
        #expect(item.expires == now + ActivityStore.defaultLifetime)
        #expect(throws: ActivityStore.Rejection.invalid) {
            try store.publish(Activity(id: "b", title: " \n ", symbolName: "hammer"), source: "s", now: now)
        }
    }

    @Test func limitsEachSource() throws {
        var store = ActivityStore()
        for index in 0..<ActivityStore.maximumPerSource { try store.publish(activity("\(index)"), source: "s", now: now) }
        #expect(throws: ActivityStore.Rejection.tooMany) { try store.publish(activity("x"), source: "s", now: now) }
        try store.publish(activity("x"), source: "other", now: now)
    }

    @Test func showsTheMostImportantThenTheNewest() throws {
        var store = ActivityStore()
        try store.publish(activity("high", priority: .high), source: "s", now: now)
        try store.publish(activity("old"), source: "s", now: now)
        try store.publish(activity("new"), source: "s", now: now)
        #expect(store.current?.activity.id == "high")
        store.end(.init(source: "s", activity: "high"))
        #expect(store.current?.activity.id == "new")
        store.removeExpired(now: now + ActivityStore.defaultLifetime)
        #expect(store.current == nil)
    }
}
