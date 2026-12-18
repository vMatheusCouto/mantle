import CoreGraphics
import Observation

/// Drives the notch on a single display.
@MainActor
@Observable
public final class NotchModel {
    public nonisolated static let expandedWidth: CGFloat = 400
    public nonisolated static let topMargin: CGFloat = 4
    public nonisolated static let bottomMargin: CGFloat = 20
    public nonisolated static let sideMargin: CGFloat = 20
    public nonisolated static let cornerRadius: CGFloat = 38
    /// The tab bar floats this far below the open panel.
    public nonisolated static let tabBarSpacing: CGFloat = 10
    public nonisolated static let tabBarHeight: CGFloat = 40
    static let closeDelay: Duration = .milliseconds(120)

    public private(set) var geometry: NotchGeometry
    /// Width added on each side of the notch while a compact activity shows.
    public var compactSlotWidth: CGFloat = 40

    private var contentHeight: CGFloat = 96

    private var machine = NotchStateMachine()
    @ObservationIgnored public let settings: MantleSettings
    @ObservationIgnored private var hoverTask: Task<Void, Never>?
    @ObservationIgnored private var peekTask: Task<Void, Never>?

    public init(geometry: NotchGeometry, settings: MantleSettings) {
        self.geometry = geometry
        self.settings = settings
    }

    public var presentation: NotchPresentation { machine.presentation }
    /// Sizes the expanded panel for the selected module.
    public func adopt(_ module: (any NotchModule)?) {
        contentHeight = module?.contentHeight ?? 96
    }

    /// Size of the visible body, excluding the flared top corners.
    public var bodySize: CGSize {
        let notch = geometry.notchRect.size
        return switch presentation {
        case .idle: notch
        case .compact: CGSize(width: notch.width + compactSlotWidth * 2, height: notch.height)
        case .peek: CGSize(width: notch.width + compactSlotWidth * 2, height: notch.height + 32)
        case .expanded: CGSize(
            width: max(Self.expandedWidth, notch.width + 96),
            height: notch.height + Self.topMargin + contentHeight + Self.bottomMargin
        )
        }
    }

    /// Area that keeps the notch open, including the tab bar and the gap above it.
    public var hoverSize: CGSize {
        var size = bodySize
        if presentation == .expanded { size.height += Self.tabBarSpacing + Self.tabBarHeight }
        return size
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
        machine.handle(.close)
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

    private func schedule(after delay: Duration, event: NotchStateMachine.Event) {
        hoverTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            self?.machine.handle(event)
        }
    }
}
