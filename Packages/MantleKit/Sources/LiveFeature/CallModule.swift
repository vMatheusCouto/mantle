import AppKit
import MantleCore
import Observation
import SwiftUI

struct Call: Equatable {
    let app: CallApp
    let start: Date
}

/// Shows an ongoing call: a short event as it starts, then its duration
/// beside the closed notch. Only knows which app is calling, never who.
@MainActor
@Observable
public final class CallModule: NotchModule {
    public let id = "calls"
    public let title: LocalizedStringResource = "Calls"
    public let symbolName = "phone"
    public let hasPanel = false

    private(set) var call: Call?
    private(set) var isAnnouncing = false
    @ObservationIgnored private let monitor = AudioProcessMonitor()
    @ObservationIgnored private var confirmation: Task<Void, Never>?
    @ObservationIgnored private var announcement: Task<Void, Never>?
    @ObservationIgnored private var checking: Task<Void, Never>?

    public init() {}

    public var compactPriority: ActivityPriority? { call == nil ? nil : .elevated }
    public var compactLeading: some View {
        Image(systemName: "phone.fill").foregroundStyle(.green).accessibilityLabel("On a call")
    }
    @ViewBuilder public var compactTrailing: some View {
        if let call { ElapsedTime(since: call.start).foregroundStyle(.green) }
    }
    public var expanded: some View { EmptyView() }

    public var alertID: String? { isAnnouncing ? call?.app.bundleID : nil }
    @ViewBuilder public var alert: some View {
        if let call { CallAlert(call: call) }
    }

    public func start() {
        monitor.start { [weak self] in self?.audioChanged() }
    }

    public func stop() {
        monitor.stop()
        confirmation?.cancel()
        show(nil)
    }

    /// Waits before believing a change, so sounds and short gaps do not count.
    private func audioChanged() {
        let app = CallDetector.app(in: monitor.processes, current: call?.app)
        confirmation?.cancel()
        guard app != call?.app else { return }
        let noticed = Date.now
        confirmation = Task { [weak self] in
            try? await Task.sleep(for: app == nil ? .seconds(2) : .seconds(1))
            guard !Task.isCancelled, let self else { return }
            let confirmed = CallDetector.app(in: monitor.processes, current: call?.app)
            guard confirmed != call?.app else { return }
            show(confirmed.map { Call(app: $0, start: noticed) })
        }
    }

    /// Some apps end a call without any event, so an ongoing one is looked at
    /// now and then. Nothing runs without a call.
    private func keepChecking() {
        guard call != nil else {
            checking?.cancel()
            checking = nil
            return
        }
        guard checking == nil else { return }
        checking = Task { [weak self] in
            while true {
                try? await Task.sleep(for: .seconds(5), tolerance: .seconds(2))
                guard !Task.isCancelled, let self else { return }
                audioChanged()
            }
        }
    }

    func show(_ call: Call?) {
        self.call = call
        keepChecking()
        announcement?.cancel()
        isAnnouncing = call != nil
        guard call != nil else { return }
        announcement = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            self?.isAnnouncing = false
        }
    }
}
