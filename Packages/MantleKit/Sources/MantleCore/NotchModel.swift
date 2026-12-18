import CoreGraphics
import Observation

/// Drives the notch on a single display.
@MainActor
@Observable
public final class NotchModel {
    public static let expandedWidth: CGFloat = 400
    public static let topMargin: CGFloat = 4
    public static let bottomMargin: CGFloat = 20
    public static let sideMargin: CGFloat = 20
    public static let cornerRadius: CGFloat = 38
    static let closeDelay: Duration = .milliseconds(120)

    public private(set) var geometry: NotchGeometry
    /// Width added on each side of the notch while a compact activity shows.
    public var compactSlotWidth: CGFloat = 40

    /// Height of the tabs with their spacing.
    static let tabsHeight: CGFloat = 32

    public private(set) var moduleShowsTabs = true
    private var contentHeight: CGFloat = 112
    private var revealsTabs = false

    private var machine = NotchStateMachine()
    @ObservationIgnored public let settings: MantleSettings
    @ObservationIgnored private var hoverTask: Task<Void, Never>?
    @ObservationIgnored private var peekTask: Task<Void, Never>?

    public init(geometry: NotchGeometry, settings: MantleSettings) {
        self.geometry = geometry
        self.settings = settings
    }

    public var presentation: NotchPresentation { machine.presentation }
    public var showsTabs: Bool { moduleShowsTabs || revealsTabs }

    /// Sizes the expanded panel for the selected module.
    public func adopt(_ module: (any NotchModule)?) {
        moduleShowsTabs = module?.showsTabs ?? true
        contentHeight = module?.contentHeight ?? 112
        revealsTabs = false
    }

    /// Brings up the tabs over a module that hides them, until it closes.
    public func toggleTabs() { revealsTabs.toggle() }

    /// Size of the visible body, excluding the flared top corners.
    public var bodySize: CGSize {
        let notch = geometry.notchRect.size
        return switch presentation {
        case .idle: notch
        case .compact: CGSize(width: notch.width + compactSlotWidth * 2, height: notch.height)
        case .peek: CGSize(width: notch.width + compactSlotWidth * 2, height: notch.height + 32)
        case .expanded: CGSize(
            width: max(Self.expandedWidth, notch.width + 96),
            height: notch.height + Self.topMargin + (showsTabs ? Self.tabsHeight : 0) + contentHeight + Self.bottomMargin
        )
        }
    }

    public func update(geometry: NotchGeometry) {
        guard geometry != self.geometry else { return }
        self.geometry = geometry
    }

    public func pointerEntered() {
        hoverTask?.cancel()
        guard settings.opensOnHover, presentation != .expanded else { return }
        schedule(after: .seconds(settings.hoverDelay), event: .open)
    }

    public func pointerExited() {
        hoverTask?.cancel()
        guard presentation == .expanded else { return }
        schedule(after: Self.closeDelay, event: .close)
    }

    public func open() {
        hoverTask?.cancel()
        machine.handle(.open)
    }

    public func close() {
        hoverTask?.cancel()
        apply(.close)
    }

    public func setHasActivity(_ isActive: Bool) {
        machine.handle(.activityChanged(isActive: isActive))
    }

    public func peek(for duration: Duration = .seconds(2)) {
        machine.handle(.peekBegan)
        peekTask?.cancel()
        peekTask = Task { [weak self] in
            try? await Task.sleep(for: duration)
            guard !Task.isCancelled else { return }
            self?.machine.handle(.peekEnded)
        }
    }

    private func apply(_ event: NotchStateMachine.Event) {
        machine.handle(event)
        if event == .close { revealsTabs = false }
    }

    private func schedule(after delay: Duration, event: NotchStateMachine.Event) {
        hoverTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            self?.apply(event)
        }
    }
}
