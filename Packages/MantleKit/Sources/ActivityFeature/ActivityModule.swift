import Foundation
import MantleCore
@_spi(Relay) import MantleSDK
import Observation
import SwiftUI

/// Shows activities that other apps publish through MantleSDK.
@MainActor
@Observable
public final class ActivityModule: NotchModule {
    public let id = "activities"
    public let title: LocalizedStringResource = "Activities"
    public let symbolName = "app.badge"

    private(set) var store = ActivityStore()
    private let announcement = Announcement<PostedActivity.ID>()
    /// Keeps one app from opening the notch again and again.
    @ObservationIgnored private var lastAnnounced: [String: Date] = [:]
    static let announcementGap: TimeInterval = 5
    /// Everyone who has posted, so people can block a sender in Settings.
    public private(set) var knownSources: [String]
    public private(set) var blockedSources: Set<String>
    @ObservationIgnored private let defaults: UserDefaults
    /// Whether to receive activities from other processes.
    @ObservationIgnored public var usesRelay = false { didSet { if isStarted { syncHost() } } }
    @ObservationIgnored private var isStarted = false
    @ObservationIgnored private var host: HostConnection?
    @ObservationIgnored private var expiry: Task<Void, Never>?
    @ObservationIgnored private let makeConnection: @MainActor () -> NSXPCConnection

    private enum Key {
        static let known = "activities.knownSources"
        static let blocked = "activities.blockedSources"
    }

    public convenience init(defaults: UserDefaults = .standard) {
        self.init(defaults: defaults) { NSXPCConnection(machServiceName: MantleService.hostName) }
    }

    init(defaults: UserDefaults, makeConnection: @escaping @MainActor () -> NSXPCConnection) {
        self.defaults = defaults
        self.makeConnection = makeConnection
        knownSources = defaults.stringArray(forKey: Key.known) ?? []
        blockedSources = Set(defaults.stringArray(forKey: Key.blocked) ?? [])
    }

    public var compactPriority: ActivityPriority? {
        switch store.current?.activity.priority {
        case nil: nil
        case .low: .background
        case .normal: .normal
        case .high: .elevated
        }
    }

    public var compactLeading: some View { ActivityIcon(activity: store.current?.activity) }
    public var compactTrailing: some View { ActivityProgressView(progress: store.current?.activity.progress) }
    public var expanded: some View { ActivityPanel(module: self) }

    public var alertID: String? { announced == nil ? nil : "\(announcement.count)" }
    @ViewBuilder public var alert: some View {
        if let announced { ActivityAlert(activity: announced) }
    }

    private var announced: Activity? {
        guard let id = announcement.value else { return nil }
        return store.items.first { $0.id == id }?.activity
    }

    public func start() {
        isStarted = true
        syncHost()
    }

    private func syncHost() {
        guard usesRelay else {
            host?.stop()
            host = nil
            return
        }
        guard host == nil else { return }
        let host = HostConnection(makeConnection: makeConnection) { [weak self] data, source in
            guard let self else { return MantleService.notRunning }
            guard let activity = try? JSONDecoder().decode(Activity.self, from: data) else {
                return "The activity could not be read."
            }
            return self.publish(activity, source: source)
        } end: { [weak self] id, source in
            self?.end(id, source: source)
        }
        host.start()
        self.host = host
    }

    public func stop() {
        isStarted = false
        host?.stop()
        host = nil
        store.removeAll()
        scheduleExpiry()
    }

    /// Returns a reason when the activity is refused.
    @discardableResult
    public func publish(_ activity: Activity, source: String) -> String? {
        guard !blockedSources.contains(source) else { return "Activities from this app are turned off." }
        do {
            try store.publish(activity, source: source, now: .now)
        } catch {
            return error == .tooMany ? "Too many activities." : "The activity is not valid."
        }
        remember(source)
        scheduleExpiry()
        if activity.opensNotch { announce(.init(source: source, activity: activity.id)) }
        return nil
    }

    func announce(_ id: PostedActivity.ID, at date: Date = .now) {
        if let last = lastAnnounced[id.source], date < last.addingTimeInterval(Self.announcementGap) { return }
        lastAnnounced[id.source] = date
        announcement.show(id, for: .seconds(6))
    }

    public func end(_ id: String, source: String) {
        store.end(.init(source: source, activity: id))
        scheduleExpiry()
    }

    func dismiss(_ id: PostedActivity.ID) {
        store.end(id)
        scheduleExpiry()
    }

    public func setBlocked(_ isBlocked: Bool, source: String) {
        if isBlocked {
            blockedSources.insert(source)
            store.removeAll(from: source)
            scheduleExpiry()
        } else {
            blockedSources.remove(source)
        }
        defaults.set(blockedSources.sorted(), forKey: Key.blocked)
    }

    private func remember(_ source: String) {
        guard !knownSources.contains(source), knownSources.count < 100 else { return }
        knownSources = (knownSources + [source]).sorted()
        defaults.set(knownSources, forKey: Key.known)
    }

    private func scheduleExpiry() {
        expiry?.cancel()
        expiry = nil
        guard let date = store.nextExpiry else { return }
        expiry = Task { [weak self] in
            try? await Task.sleep(for: .seconds(date.timeIntervalSinceNow), clock: .continuous)
            guard !Task.isCancelled, let self else { return }
            self.store.removeExpired(now: .now)
            self.scheduleExpiry()
        }
    }
}
