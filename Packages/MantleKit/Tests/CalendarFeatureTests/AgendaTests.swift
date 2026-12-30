import Foundation
import SwiftUI
import Testing
@testable import CalendarFeature

struct AgendaTests {
    private let base = Date(timeIntervalSinceReferenceDate: 800_000_000)

    private func event(_ id: String, at minutes: Double, length: Double = 30, isAllDay: Bool = false) -> CalendarEvent {
        let start = base + minutes * 60
        return CalendarEvent(id: id, title: id, start: start, end: start + length * 60, isAllDay: isAllDay)
    }

    @Test func announcesEventsOnlyNearTheirStart() {
        let agenda = Agenda(events: [event("a", at: 20)])
        #expect(agenda.upcoming(at: base) == nil)
        #expect(agenda.upcoming(at: base + 5 * 60)?.id == "a")
        #expect(agenda.upcoming(at: base + 24 * 60)?.id == "a")
        #expect(agenda.upcoming(at: base + 25 * 60) == nil)
    }

    @Test func prefersTheClosestEventAndIgnoresAllDayOnes() {
        let agenda = Agenda(events: [event("all", at: 0, isAllDay: true), event("a", at: 12), event("b", at: 2)])
        #expect(agenda.upcoming(at: base)?.id == "b")
    }

    @Test func wakesAtTheNextBoundary() {
        let agenda = Agenda(events: [event("a", at: 20)])
        #expect(agenda.nextChange(after: base) == base + 5 * 60)
        #expect(agenda.nextChange(after: base + 5 * 60) == base + 20 * 60)
        #expect(agenda.nextChange(after: base + 50 * 60) == nil)
    }

    @Test func findsMeetingLinksAndRejectsLookalikes() {
        let notes = "Agenda: https://example.com/doc Join: https://us02web.zoom.us/j/123"
        #expect(MeetingLink.find(url: nil, texts: [nil, notes])?.host() == "us02web.zoom.us")
        #expect(MeetingLink.find(url: URL(string: "https://evilzoom.us/j/1"), texts: []) == nil)
    }

    @Test(arguments: [0, 25, 59.9]) func countsMinutesFromTheEvent(second: TimeInterval) {
        let start = Date(timeIntervalSinceReferenceDate: 60_000 + second), now = start - 593
        let tick = CalendarCompactTime.firstTick(before: start, now: now)
        #expect(tick <= now && now < tick + 60)
        #expect(CalendarCompactTime.remaining(until: start, from: tick) == CalendarCompactTime.remaining(until: start, from: now))
        #expect(CalendarCompactTime.remaining(until: start, from: tick + 60) == CalendarCompactTime.remaining(until: start, from: now + 60))
    }

    @Test @MainActor func minutesTurnIntoACountdownWithoutChangingTheNotch() {
        func width(_ left: TimeInterval) -> CGFloat {
            let event = CalendarEvent(id: "a", title: "Review", start: .now + left, end: .now + left + 1800)
            return NSHostingView(rootView: CalendarCompactTime(event: event).font(.system(size: 13, weight: .semibold)).fixedSize()).fittingSize.width
        }
        // Fits the narrowest slot, with its margins.
        for left in [900.0, 290, 59, -20] { #expect((8...42).contains(width(left)), "\(left): \(width(left))") }
    }
}
