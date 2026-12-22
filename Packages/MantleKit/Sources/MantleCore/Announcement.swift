import Observation

/// Something a module shows for a few seconds in a short event.
@MainActor
@Observable
public final class Announcement<Value: Sendable> {
    public private(set) var value: Value?
    /// Changes with every announcement, so a repeated value shows again.
    public private(set) var count = 0
    @ObservationIgnored private var expiry: Task<Void, Never>?

    public nonisolated init() {}

    public func show(_ value: Value, for duration: Duration = .seconds(5)) {
        self.value = value
        count += 1
        expiry?.cancel()
        expiry = Task { [weak self] in
            try? await Task.sleep(for: duration)
            guard !Task.isCancelled else { return }
            self?.value = nil
        }
    }

    public func end() {
        expiry?.cancel()
        if value != nil { value = nil }
    }
}
