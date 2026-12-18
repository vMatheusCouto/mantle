/// Pure transition logic for the notch surface.
///
/// Timing lives in `NotchModel`; this type only answers which presentation
/// follows from an event, which keeps every transition testable.
public struct NotchStateMachine: Sendable, Equatable {
    public enum Event: Sendable, Equatable {
        case open
        case close
        case activityChanged(isActive: Bool)
        case peekBegan
        case peekEnded
    }

    public private(set) var presentation: NotchPresentation = .idle
    public private(set) var hasActivity = false

    public init() {}

    private var resting: NotchPresentation { hasActivity ? .compact : .idle }

    public mutating func handle(_ event: Event) {
        switch event {
        case .open:
            presentation = .expanded
        case .close:
            presentation = resting
        case .activityChanged(let isActive):
            hasActivity = isActive
            if presentation == .idle || presentation == .compact { presentation = resting }
        case .peekBegan:
            if presentation != .expanded { presentation = .peek }
        case .peekEnded:
            if presentation == .peek { presentation = resting }
        }
    }
}
