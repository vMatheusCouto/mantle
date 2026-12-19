/// Pure transition logic for the notch surface.
///
/// Timing lives in `NotchModel`; this type only answers which presentation
/// follows from an event, which keeps every transition testable.
public struct NotchStateMachine: Sendable, Equatable {
    public enum Event: Sendable, Equatable {
        case open
        case close
        case activityChanged(isActive: Bool)
        case alertChanged(isActive: Bool)
        case filesChanged(isPresent: Bool)
    }

    public private(set) var presentation: NotchPresentation = .idle
    public private(set) var hasActivity = false

    public init() {}

    private var hasAlert = false

    private var resting: NotchPresentation { hasAlert ? .peek : hasActivity ? .compact : .idle }

    public mutating func handle(_ event: Event) {
        switch event {
        case .open:
            guard presentation != .files else { return }
            // Opening the panel answers the event.
            hasAlert = false
            presentation = .expanded
        case .close:
            guard presentation != .files else { return }
            presentation = resting
        case .activityChanged(let isActive):
            hasActivity = isActive
            if presentation != .expanded, presentation != .files { presentation = resting }
        case .alertChanged(let isActive):
            guard presentation != .expanded else { return }
            hasAlert = isActive
            if presentation != .files { presentation = resting }
        case .filesChanged(let isPresent):
            if isPresent { presentation = .files } else if presentation == .files { presentation = resting }
        }
    }
}
