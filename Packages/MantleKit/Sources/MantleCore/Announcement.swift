import Foundation
import Observation

/// The notches whose short event is under the pointer now.
@MainActor
public enum AnnouncementHold {
    private static let holders = NSHashTable<AnyObject>.weakObjects()
    public static var isOn: Bool { !holders.allObjects.isEmpty }

    static func set(_ isHeld: Bool, by holder: AnyObject) {
        if isHeld { holders.add(holder) } else { holders.remove(holder) }
    }
}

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
            // Never away from under the pointer, which may be on its way to a button.
            while !Task.isCancelled, AnnouncementHold.isOn { try? await Task.sleep(for: .milliseconds(700)) }
            guard !Task.isCancelled else { return }
            self?.value = nil
        }
    }

    public func end() {
        expiry?.cancel()
        if value != nil { value = nil }
    }
}
