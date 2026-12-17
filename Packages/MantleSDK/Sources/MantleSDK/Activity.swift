import Foundation

/// A live activity another app publishes to the notch.
///
/// Activities are plain values: the client describes *what* to show and
/// Mantle decides *how*, so every activity matches the system look.
public struct Activity: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var title: String
    public var subtitle: String?
    /// An SF Symbol name shown in the compact notch.
    public var symbolName: String
    public var progress: Progress?
    public var priority: Priority
    /// Seconds after the last update before Mantle removes the activity.
    public var staleAfter: TimeInterval?

    public init(
        id: String,
        title: String,
        subtitle: String? = nil,
        symbolName: String,
        progress: Progress? = nil,
        priority: Priority = .normal,
        staleAfter: TimeInterval? = nil
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.symbolName = symbolName
        self.progress = progress
        self.priority = priority
        self.staleAfter = staleAfter
    }
}

extension Activity {
    public enum Progress: Codable, Sendable, Hashable {
        /// Work is ongoing but has no measurable completion.
        case indeterminate
        /// Fraction completed, from 0 to 1.
        case determinate(Double)
        /// Counts toward a date, rendered as a live timer.
        case countdown(until: Date)
    }

    public enum Priority: Int, Codable, Sendable, Comparable {
        case low = 25
        case normal = 50
        case high = 75

        public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
    }
}
