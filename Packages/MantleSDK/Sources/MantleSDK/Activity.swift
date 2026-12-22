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
    /// Opens the notch for a moment to show this update. Meant for news the
    /// person waits for, such as finished work or a question.
    public var opensNotch: Bool

    public init(
        id: String,
        title: String,
        subtitle: String? = nil,
        symbolName: String,
        progress: Progress? = nil,
        priority: Priority = .normal,
        staleAfter: TimeInterval? = nil,
        opensNotch: Bool = false
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.symbolName = symbolName
        self.progress = progress
        self.priority = priority
        self.staleAfter = staleAfter
        self.opensNotch = opensNotch
    }

    /// Apps built with an earlier version leave newer values out.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        title = try values.decode(String.self, forKey: .title)
        subtitle = try values.decodeIfPresent(String.self, forKey: .subtitle)
        symbolName = try values.decode(String.self, forKey: .symbolName)
        progress = try values.decodeIfPresent(Progress.self, forKey: .progress)
        priority = try values.decodeIfPresent(Priority.self, forKey: .priority) ?? .normal
        staleAfter = try values.decodeIfPresent(TimeInterval.self, forKey: .staleAfter)
        opensNotch = try values.decodeIfPresent(Bool.self, forKey: .opensNotch) ?? false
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
