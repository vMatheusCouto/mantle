import MantleCore
import Observation
import SwiftUI

public struct NewsPoint: Sendable {
    let text: LocalizedStringResource
    let symbol: String

    public init(_ text: LocalizedStringResource, symbol: String) {
        self.text = text
        self.symbol = symbol
    }
}

/// Only shows the update; the app does the work.
@MainActor
@Observable
public final class UpdateModule: NotchModule {
    enum Phase: Equatable {
        case checking, current, failed
        case offered(String)
        case loading(Double)
        case installing
        case updated(String)
    }

    public let id = "update"
    public let title: LocalizedStringResource = "Update"
    public let symbolName = "arrow.down.circle"
    public let hasPanel = false

    private(set) var phase: Phase?
    /// Whether the notch is open for it. A long download goes on beside the notch.
    private(set) var isOpen = false
    private(set) var news: [NewsPoint] = []
    private(set) var isReading = false
    @ObservationIgnored private var closesAt = ContinuousClock.now
    @ObservationIgnored private var expiry: Task<Void, Never>?
    @ObservationIgnored private var answer: ((Bool) -> Void)?

    public init() {}

    public var compactPriority: ActivityPriority? {
        if case .loading = phase { .elevated } else { nil }
    }

    public var compactLeading: some View { Image(systemName: "arrow.down").foregroundStyle(.white) }
    public var compactTrailing: some View { UpdateRing(progress: progress, lineWidth: 2.5).frame(width: 16, height: 16) }
    public var expanded: some View { EmptyView() }

    // The same throughout, so each step turns into the next.
    public var alertID: String? { isOpen ? "update" : nil }
    public var alertHeight: CGFloat {
        isReading ? NotchModel.alertHeight + UpdateAlert.listHeight(news.count) : NotchModel.alertHeight
    }
    @ViewBuilder public var alert: some View { UpdateAlert(module: self) }

    var progress: Double {
        switch phase {
        case .loading(let value): value
        case .installing, .updated, .current: 1
        default: 0
        }
    }

    /// Whether it waits for something, rather than reporting how it went.
    public var isBusy: Bool {
        switch phase {
        case .checking, .offered, .loading: true
        default: false
        }
    }

    public func start() {}
    public func stop() { end() }

    public func check() { show(.checking) }
    public func reportCurrent() { show(.current, for: .seconds(4)) }
    public func reportFailure() { show(.failed, for: .seconds(6)) }

    /// - Parameter answer: Whether to install it. Called once; no answer means not now.
    public func offer(_ version: String, answer: @escaping (Bool) -> Void) {
        reply(false)
        self.answer = answer
        show(.offered(version), for: .seconds(20))
    }

    func reply(_ installs: Bool) {
        guard let answer else { return }
        self.answer = nil
        if installs { show(.loading(0), for: .seconds(4)) } else { end() }
        answer(installs)
    }

    public func load(_ progress: Double) {
        let value = min(max(progress, 0), 1)
        if case .loading = phase { phase = .loading(value) } else { show(.loading(value), for: .seconds(4)) }
    }

    /// Returns once the ring has closed, so the app may quit.
    public func install() async {
        show(.installing)
        try? await Task.sleep(for: .seconds(1.6))
    }

    /// Returns once the notch may close.
    public func celebrate(_ version: String, news: [NewsPoint] = []) async {
        show(.updated(version))
        self.news = news
        closesAt = .now + .seconds(news.isEmpty ? 3.4 : 8)
        await waitToClose()
    }

    public func showNews(_ news: [NewsPoint], of version: String) async {
        guard !isBusy, phase != .installing else { return }
        show(.updated(version))
        self.news = news
        read()
        await waitToClose()
    }

    func read() {
        closesAt = .now + .seconds(15)
        isReading = true
    }

    private func waitToClose() async {
        while case .updated = phase, !Task.isCancelled {
            // Never away from under the pointer.
            if .now >= closesAt, !AnnouncementHold.isOn { return end() }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    public func end() {
        expiry?.cancel()
        isOpen = false
        phase = nil
        isReading = false
        reply(false)
    }

    private func show(_ phase: Phase, for duration: Duration? = nil) {
        expiry?.cancel()
        self.phase = phase
        isReading = false
        isOpen = true
        guard let duration else { return }
        expiry = Task { [weak self] in
            try? await Task.sleep(for: duration)
            guard !Task.isCancelled, let self else { return }
            if case .loading = self.phase { self.isOpen = false } else { self.end() }
        }
    }
}
