import AppKit
import Foundation
import MantleSDK

struct PostedActivity: Identifiable, Sendable, Equatable {
    struct ID: Hashable, Sendable {
        let source: String
        let activity: String
    }

    var id: ID { ID(source: source, activity: activity.id) }
    let source: String
    var activity: Activity
    var expires: Date
}

/// Activities from other apps. Everything in them is untrusted, so text and
/// counts are bounded before anything is shown.
struct ActivityStore: Sendable, Equatable {
    enum Rejection: Error, Equatable { case invalid, tooMany }

    static let maximumPerSource = 8
    static let maximumTotal = 32
    static let defaultLifetime: TimeInterval = 60 * 60
    static let maximumLifetime: TimeInterval = 24 * 60 * 60

    private(set) var items: [PostedActivity] = []

    /// Highest priority first; the most recently added wins a tie.
    var current: PostedActivity? {
        items.reversed().max { $0.activity.priority < $1.activity.priority }
    }

    var nextExpiry: Date? { items.map(\.expires).min() }

    mutating func publish(_ activity: Activity, source: String, now: Date) throws(Rejection) {
        guard let activity = Self.sanitize(activity) else { throw .invalid }
        let lifetime = min(max(activity.staleAfter ?? Self.defaultLifetime, 1), Self.maximumLifetime)
        let item = PostedActivity(source: source, activity: activity, expires: now + lifetime)
        if let index = items.firstIndex(where: { $0.id == item.id }) {
            items[index] = item
            return
        }
        guard items.count < Self.maximumTotal,
              items.count(where: { $0.source == source }) < Self.maximumPerSource else { throw .tooMany }
        items.append(item)
    }

    mutating func end(_ id: PostedActivity.ID) { items.removeAll { $0.id == id } }
    mutating func removeExpired(now: Date) { items.removeAll { $0.expires <= now } }
    mutating func removeAll(from source: String) { items.removeAll { $0.source == source } }
    mutating func removeAll() { items.removeAll() }

    private static func sanitize(_ activity: Activity) -> Activity? {
        var result = activity
        result.title = clean(activity.title, limit: 120)
        result.subtitle = activity.subtitle.map { clean($0, limit: 160) }.flatMap { $0.isEmpty ? nil : $0 }
        guard !result.title.isEmpty, !activity.id.isEmpty, activity.id.count <= 128 else { return nil }
        if NSImage(systemSymbolName: activity.symbolName, accessibilityDescription: nil) == nil {
            result.symbolName = "app.badge"
        }
        if case .determinate(let value) = activity.progress {
            result.progress = value.isFinite ? .determinate(min(max(value, 0), 1)) : .indeterminate
        }
        if let lifetime = activity.staleAfter, !lifetime.isFinite { result.staleAfter = nil }
        return result
    }

    private static func clean(_ text: String, limit: Int) -> String {
        String(text.prefix(limit)).split(whereSeparator: \.isNewline).joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
    }
}
