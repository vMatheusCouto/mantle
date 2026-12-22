import Foundation

struct CalendarEvent: Identifiable, Sendable, Equatable {
    struct Color: Sendable, Equatable {
        var red: Double
        var green: Double
        var blue: Double
    }

    let id: String
    var title: String
    var start: Date
    var end: Date
    var isAllDay = false
    var location: String?
    var link: URL?
    var color = Color(red: 1, green: 0.3, blue: 0.3)
}

/// Which event matters now, and when that answer changes next.
struct Agenda: Sendable, Equatable {
    static let graceTime: TimeInterval = 5 * 60

    var events: [CalendarEvent] = []
    /// How long before its start an event appears.
    var leadTime: TimeInterval = 15 * 60

    private var timed: [CalendarEvent] { events.filter { !$0.isAllDay } }

    /// The event to announce in the compact notch.
    func upcoming(at now: Date) -> CalendarEvent? {
        timed
            .filter { now >= $0.start - leadTime && now < min($0.start + Self.graceTime, $0.end) }
            .min { abs($0.start.timeIntervalSince(now)) < abs($1.start.timeIntervalSince(now)) }
    }

    /// The event that a boundary from `nextChange` belongs to, if it is news.
    func announced(at date: Date) -> CalendarEvent? {
        timed.first { $0.start == date } ?? timed.first { $0.start - leadTime == date }
    }

    /// Events still worth listing, in order.
    func remaining(at now: Date) -> [CalendarEvent] {
        events.filter { $0.end > now }.sorted { ($0.start, $0.title) < ($1.start, $1.title) }
    }

    func nextChange(after now: Date) -> Date? {
        timed
            .flatMap { [$0.start - leadTime, $0.start, $0.start + Self.graceTime, $0.end] }
            .filter { $0 > now }
            .min()
    }
}

enum MeetingLink {
    private static let hosts = ["zoom.us", "meet.google.com", "teams.microsoft.com", "teams.live.com", "webex.com", "facetime.apple.com", "whereby.com"]

    /// Finds a video call link in any of the event's text fields.
    static func find(url: URL?, texts: [String?]) -> URL? {
        if let url, isMeeting(url) { return url }
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        for text in texts.compactMap(\.self) {
            let range = NSRange(text.startIndex..., in: text)
            let links = detector.matches(in: text, range: range).compactMap(\.url)
            if let link = links.first(where: isMeeting) { return link }
        }
        return nil
    }

    private static func isMeeting(_ url: URL) -> Bool {
        guard url.scheme == "https", let host = url.host()?.lowercased() else { return false }
        return hosts.contains { host == $0 || host.hasSuffix("." + $0) }
    }
}
