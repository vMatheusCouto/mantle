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
    public var isAllowed: Bool { access == .granted }
    /// Whether it was refused before, so only System Settings can change it.
    public var needsSettings: Bool { access == .denied }
    private(set) var upcoming: CalendarEvent?
    private(set) var remaining: [CalendarEvent] = []
    private let announcement = Announcement<CalendarEvent>()
    @ObservationIgnored private var agenda = Agenda()
    @ObservationIgnored private let settings: MantleSettings?
    @ObservationIgnored private let store = CalendarStore()
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var loading: Task<Void, Never>?
    @ObservationIgnored private var nextChange: Task<Void, Never>?

    public init(settings: MantleSettings? = nil) { self.settings = settings }

    public var compactPriority: ActivityPriority? { upcoming == nil ? nil : .elevated }
    public var compactLeading: some View { CalendarCompactIcon(event: upcoming) }
    public var compactTrailing: some View { CalendarCompactTime(event: upcoming) }
    public var expanded: some View { CalendarPanel(module: self) }

    public var alertID: String? { announcement.value == nil ? nil : "\(announcement.count)" }
    @ViewBuilder public var alert: some View {
        if let event = announcement.value { CalendarAlert(event: event) { [announcement] in announcement.end() } }
    }

    public func start() {
        guard observers.isEmpty else { return }
        observers = [Notification.Name.EKEventStoreChanged, .NSCalendarDayChanged, .NSSystemClockDidChange].map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.reload() }
            }
        }
        refreshAccess()
        observeLeadTime()
    }

    public func stop() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        loading?.cancel()
        nextChange?.cancel()
        agenda = Agenda()
        upcoming = nil
        remaining = []
        announcement.end()
    }

    private func observeLeadTime() {
        guard let settings else { return }
        agenda.leadTime = withObservationTracking {
            TimeInterval(settings.calendarLeadMinutes * 60)
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self, !self.observers.isEmpty else { return }
                self.observeLeadTime()
                self.update()
            }
        }
    }

    /// Asks only after the user presses a button that says so.
    public func requestAccess() {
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

    public func refreshAccess() {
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
            show(Agenda(events: events, leadTime: agenda.leadTime))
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
            self?.reach(date)
        }
    }

    /// Announces a made-up event.
    public func demonstrate() {
        let start = Date.now + 600
        announcement.show(CalendarEvent(
            id: "sample", title: String(localized: "Lunch with Friends"), start: start, end: start + 3600,
            link: URL(string: "https://facetime.apple.com")
        ), for: .seconds(3600))
    }

    /// Announces the event as it first appears and again as it starts. Events
    /// already under way when Mantle opens are not news.
    func reach(_ date: Date) {
        update()
        guard let event = agenda.announced(at: date) else { return }
        announcement.show(event, for: .seconds(10))
    }
}
