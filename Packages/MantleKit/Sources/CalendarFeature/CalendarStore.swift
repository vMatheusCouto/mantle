import AppKit
import EventKit

/// Reads EventKit away from the main actor and returns plain values.
actor CalendarStore {
    private let store = EKEventStore()

    nonisolated static var isAuthorized: Bool { EKEventStore.authorizationStatus(for: .event) == .fullAccess }
    nonisolated static var canAsk: Bool { EKEventStore.authorizationStatus(for: .event) == .notDetermined }

    func requestAccess() async -> Bool {
        (try? await store.requestFullAccessToEvents()) ?? false
    }

    func events(from start: Date, to end: Date) -> [CalendarEvent] {
        store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: nil))
            .filter { $0.status != .canceled && !Self.isDeclined($0) }
            .map(Self.convert)
    }

    private static func isDeclined(_ event: EKEvent) -> Bool {
        event.attendees?.contains { $0.isCurrentUser && $0.participantStatus == .declined } ?? false
    }

    private static func convert(_ event: EKEvent) -> CalendarEvent {
        var result = CalendarEvent(
            // Occurrences of a repeating event share an identifier.
            id: "\(event.calendarItemIdentifier)@\(event.startDate.timeIntervalSinceReferenceDate)",
            title: event.title ?? "",
            start: event.startDate,
            end: event.endDate,
            isAllDay: event.isAllDay,
            location: event.location.flatMap { $0.isEmpty ? nil : $0 },
            link: MeetingLink.find(url: event.url, texts: [event.location, event.notes])
        )
        if let color = event.calendar?.color.usingColorSpace(.sRGB) {
            result.color = .init(red: color.redComponent, green: color.greenComponent, blue: color.blueComponent)
        }
        return result
    }
}
