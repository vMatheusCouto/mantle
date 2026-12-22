import AppKit
import MantleCore
import Observation
import SwiftUI

/// Shows how long the screen has been recorded or shared.
@MainActor
@Observable
public final class RecordingModule: NotchModule {
    public let id = "recording"
    public let title: LocalizedStringResource = "Screen Recording"
    public let symbolName = "record.circle"
    public let hasPanel = false

    static let shortestAnnounced: TimeInterval = 5
    private(set) var startDate: Date?
    /// Only the end is announced. An event at the start would be in the recording.
    private let announcement = Announcement<TimeInterval>()
    @ObservationIgnored private var polling: Task<Void, Never>?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    public init() {}

    public var compactPriority: ActivityPriority? { startDate == nil ? nil : .elevated }
    public var compactLeading: some View {
        Image(systemName: "record.circle.fill").foregroundStyle(.red).accessibilityLabel("Recording the screen")
    }
    @ViewBuilder public var compactTrailing: some View {
        if let startDate { ElapsedTime(since: startDate).foregroundStyle(.red) }
    }
    public var expanded: some View { EmptyView() }

    public var alertID: String? { announcement.value == nil ? nil : "\(announcement.count)" }
    @ViewBuilder public var alert: some View {
        if let duration = announcement.value { RecordingAlert(duration: duration) }
    }

    public func start() {
        // Without the system call there is nothing to show.
        guard observers.isEmpty, ScreenWatcher.isAvailable else { return }
        let center = NSWorkspace.shared.notificationCenter
        observers = [
            center.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.stopPolling() }
            },
            center.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.startPolling() }
            },
        ]
        startPolling()
    }

    public func stop() {
        stopPolling()
        observers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        observers = []
        startDate = nil
        announcement.end()
    }

    /// macOS posts no event for this. Asking is cheap, and the tolerance lets
    /// the system batch wakeups.
    private func startPolling() {
        guard polling == nil else { return }
        polling = Task { [weak self] in
            while !Task.isCancelled {
                self?.update(isRecording: ScreenWatcher.isWatching)
                try? await Task.sleep(for: .seconds(2), tolerance: .seconds(1))
            }
        }
    }

    private func stopPolling() {
        polling?.cancel()
        polling = nil
    }

    func update(isRecording: Bool, at date: Date = .now) {
        if isRecording, startDate == nil {
            startDate = date
            announcement.end()
        } else if !isRecording, let start = startDate {
            startDate = nil
            // Screenshots and checks by other apps also count for a moment.
            let duration = date.timeIntervalSince(start)
            if duration >= Self.shortestAnnounced { announcement.show(duration) }
        }
    }
}

/// Asks the window server whether anything is capturing the screen. There is
/// no public way to, so the function is looked up and may be missing.
enum ScreenWatcher {
    private typealias Function = @convention(c) () -> Bool

    private static let function: Function? = {
        guard let library = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY),
              let symbol = dlsym(library, "CGSIsScreenWatcherPresent") ?? dlsym(library, "SLSIsScreenWatcherPresent")
        else { return nil }
        return unsafeBitCast(symbol, to: Function.self)
    }()

    static var isAvailable: Bool { function != nil }
    static var isWatching: Bool { function?() ?? false }
}
