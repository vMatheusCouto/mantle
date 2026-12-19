/// How long paused media stays in the notch.
public enum MediaStay: String, CaseIterable, Sendable, Identifiable {
    case none, oneMinute, fiveMinutes, fifteenMinutes, oneHour, always

    public var id: Self { self }

    /// Nil if it stays until the player closes.
    public var seconds: Double? {
        switch self {
        case .none: 0
        case .oneMinute: 60
        case .fiveMinutes: 300
        case .fifteenMinutes: 900
        case .oneHour: 3600
        case .always: nil
        }
    }
}
