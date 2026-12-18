import AppKit
import EventKit
import MantleCore
import Observation
import SwiftUI

@MainActor
@Observable
public final class CalendarModule: NotchModule {
    enum Access { case notDetermined, denied, granted }

    public let id = "calendar"
    public let title: LocalizedStringResource = "Calendar"
    public let symbolName = "calendar"

    var access: Access = .notDetermined
    private(set) var upcoming: CalendarEvent?
    private(set) var remaining: [CalendarEvent] = []
    @ObservationIgnored private var agenda = Agenda()
    @ObservationIgnored private let store = CalendarStore()
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var loading: Task<Void, Never>?
    @ObservationIgnored private var nextChange: Task<Void, Never>?

    public init() {}

    public var compactPriority: ActivityPriority? { upcoming == nil ? nil : .elevated }
    public var compactLeading: some View { CalendarCompactIcon(event: upcoming) }
    public var compactTrailing: some View { CalendarCompactTime(event: upcoming) }
    public var expanded: some View { CalendarPanel(module: self) }

    public func start() {
        guard observers.isEmpty else { return }
        observers = [Notification.Name.EKEventStoreChanged, .NSCalendarDayChanged, .NSSystemClockDidChange].map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.reload() }
            }
        }
        refreshAccess()
    }

    public func stop() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        loading?.cancel()
        nextChange?.cancel()
        agenda = Agenda()
        upcoming = nil
        remaining = []
    }

    /// Asks only after the user presses the button in the panel.
    func requestAccess() {
        guard CalendarStore.canAsk else {
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
                NSWorkspace.shared.open(url)
            }
            return
        }
        Task {
            _ = await store.requestAccess()
            refreshAccess()
        }
    }

    func refreshAccess() {
        access = CalendarStore.isAuthorized ? .granted : CalendarStore.canAsk ? .notDetermined : .denied
        reload()
    }

    private func reload() {
        guard access == .granted, !observers.isEmpty else { return }
        loading?.cancel()
        loading = Task {
            let start = Calendar.current.startOfDay(for: .now)
            let end = Calendar.current.date(byAdding: .day, value: 2, to: start) ?? start.addingTimeInterval(172_800)
            let events = await store.events(from: start, to: end)
            guard !Task.isCancelled else { return }
            show(Agenda(events: events))
        }
    }

    func show(_ agenda: Agenda) {
        self.agenda = agenda
        update()
    }

    /// The event the panel gives most room.
    var featured: CalendarEvent? {
        upcoming ?? remaining.first { !$0.isAllDay } ?? remaining.first
    }

    /// Recomputes once, then sleeps until the next event boundary.
    private func update() {
        let now = Date.now
        upcoming = agenda.upcoming(at: now)
        remaining = agenda.remaining(at: now)
        nextChange?.cancel()
        guard let date = agenda.nextChange(after: now) else { return }
        nextChange = Task { [weak self] in
            try? await Task.sleep(for: .seconds(date.timeIntervalSinceNow + 0.1), clock: .continuous)
            guard !Task.isCancelled else { return }
            self?.update()
        }
    }
}
