import CoreGraphics
import Observation

@MainActor
@Observable
public final class NotchModel {
    public nonisolated static let topMargin: CGFloat = 4
    public nonisolated static let bottomMargin: CGFloat = 20
    public nonisolated static let sideMargin: CGFloat = 20
    public nonisolated static let cornerRadius: CGFloat = 38
    public nonisolated static let tabBarSpacing: CGFloat = 10
    public nonisolated static let tabBarHeight: CGFloat = 40
    public nonisolated static let sideControlsWidth: CGFloat = 46
    static let closeDelay: Duration = .milliseconds(300)
    /// How far beside the open notch the pointer may stray.
    public nonisolated static let forgiveness: CGFloat = 20

    public private(set) var geometry: NotchGeometry
    public nonisolated static let compactMargin: CGFloat = 10
    static let compactSlotRange: ClosedRange<CGFloat> = 40...130

    /// Equal on both sides, so the body stays centered on the notch.
    public private(set) var compactSlotWidth: CGFloat = 42

    public func fitCompact(leading: CGFloat, trailing: CGFloat) {
        let width = max(leading, trailing).rounded(.up) + Self.compactMargin * 2
        let slot = min(max(width, Self.compactSlotRange.lowerBound), Self.compactSlotRange.upperBound)
        if slot != compactSlotWidth { compactSlotWidth = slot }
    }

    public var hasSideControls = false
    public let drop = FileDropModel()

    public private(set) var pull = CGSize.zero
    @ObservationIgnored private var swipe = SwipeTracker()
    /// Answers a sideways swipe. Returns whether anything happened.
    @ObservationIgnored public var onSidewaysSwipe: (_ forward: Bool) -> Bool = { _ in false }
    /// The same over the open notch, where the content follows the fingers.
    @ObservationIgnored public var onSidewaysDrag: (_ offset: CGFloat) -> Bool = { _ in false }
    @ObservationIgnored public var onSidewaysDragEnd: (_ velocity: CGFloat) -> Bool = { _ in false }
    @ObservationIgnored public var onWillOpen: () -> Void = {}
    /// Whether a button is held or a menu is open, so the notch has to wait.
    @ObservationIgnored public var isBusy: () -> Bool = { false }
    /// The keyboard has the notch, so it stays open without the pointer.
    @ObservationIgnored public var isHeld = false {
        didSet { if !isHeld, !isPointerInside, presentation == .expanded { closeSoon() } }
    }

    private var contentHeight: CGFloat = 96
    public private(set) var isPointerInside = false

    private var machine = NotchStateMachine()
    @ObservationIgnored public let settings: MantleSettings
    @ObservationIgnored private var hoverTask: Task<Void, Never>?

    public init(geometry: NotchGeometry, settings: MantleSettings) {
        self.geometry = geometry
        self.settings = settings
    }

    /// Activities stay out of the way of a full-screen app until the pointer
    /// reaches the notch. Short events and an open notch still show.
    public var presentation: NotchPresentation {
        let presentation = machine.presentation
        return presentation == .compact && isTuckedAway ? .idle : presentation
    }

    public var isFullScreen = false
    private var isTuckedAway: Bool { isFullScreen && !isPointerInside }
    /// A drawn notch has no hardware to blend into, so it leaves entirely.
    public var isHidden: Bool { isTuckedAway && !geometry.hasHardwareNotch && presentation == .idle }

    public func adopt(_ module: (any NotchModule)?) {
        contentHeight = module?.contentHeight ?? 96
    }

    public var bodySize: CGSize {
        let notch = geometry.notchRect.size
        return switch presentation {
        case .idle: CGSize(width: notch.width + swell.width, height: notch.height + swell.height + pull.height)
        case .compact: CGSize(width: compactWidth + swell.width, height: compactHeight + swell.height + pull.height)
        case .peek: alertSize
        case .expanded: expandedSize
        case .files: filesSize
        }
    }

    private var filesSize: CGSize {
        CGSize(width: FileDropModel.width, height: geometry.notchRect.height + FileDropModel.height)
    }

    /// The menu bar ends one point below a hardware notch. Content beside the
    /// notch lines up with the menu bar.
    public var compactHeight: CGFloat { geometry.notchRect.height + (geometry.hasHardwareNotch ? 1 : 0) }

    public var compactWidth: CGFloat { geometry.notchRect.width + compactSlotWidth * 2 }

    /// Final size of the open body. Content is laid out at this size from the
    /// start, so it does not reflow while the notch grows around it.
    public var expandedSize: CGSize {
        let notch = geometry.notchRect.size
        return CGSize(
            width: max(CGFloat(settings.panelWidth), notch.width + 96),
            height: notch.height + Self.topMargin + contentHeight + Self.bottomMargin
        )
    }

    public nonisolated static let alertHeight: CGFloat = 88
    public var alertHeight = NotchModel.alertHeight

    public var alertSize: CGSize {
        let notch = geometry.notchRect.size
        return CGSize(width: max(350, notch.width + 96), height: notch.height + alertHeight)
    }

    private var swell: CGSize { isPointerInside ? CGSize(width: 8, height: 3) : .zero }

    public var hoverSize: CGSize {
        var size = bodySize
        if presentation == .expanded { size.height += Self.tabBarSpacing + (drop.isFromDock ? FileDropModel.barHeight : Self.tabBarHeight) }
        return size
    }

    public var hoverMargin: CGFloat { presentation == .expanded ? Self.forgiveness : 0 }

    public var hoverLeading: CGFloat { presentation == .expanded && hasSideControls ? Self.sideControlsWidth : 0 }

    public func update(geometry: NotchGeometry) {
        guard geometry != self.geometry else { return }
        self.geometry = geometry
    }

    public func pointerEntered() {
        isPointerInside = true
        AnnouncementHold.set(presentation == .peek, by: self)
        hoverTask?.cancel()
        // A short event may have buttons, so it stays under the pointer.
        guard settings.opensOnHover, presentation != .expanded, presentation != .peek else { return }
        hoverTask = Task { [weak self, delay = settings.hoverDelay] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            self?.expand()
        }
    }

    public func pointerExited() {
        isPointerInside = false
        AnnouncementHold.set(false, by: self)
        hoverTask?.cancel()
        guard presentation == .expanded, !isHeld else { return }
        closeSoon()
    }

    private func closeSoon() {
        hoverTask?.cancel()
        hoverTask = Task { [weak self] in
            repeat {
                try? await Task.sleep(for: Self.closeDelay)
                guard !Task.isCancelled else { return }
            } while self?.isBusy() == true
            self?.machine.handle(.close)
        }
    }

    public func swipeBegan() {
        // Fingers on the trackpad mean a swipe, not a pointer at rest.
        hoverTask?.cancel()
        swipe = SwipeTracker()
    }

    /// Returns whether the movement did something just now.
    @discardableResult
    public func swipeMoved(by delta: CGSize, at time: Double = 0) -> Bool {
        guard presentation != .files else { return false }
        if presentation == .expanded {
            if swipe.follow(delta, at: time) == .up { close() }
            return swipe.isSideways ? onSidewaysDrag(swipe.total.width) : false
        }
        let result = swipe.move(by: delta)
        let isClosed = presentation == .idle || presentation == .compact
        let next = isClosed ? swipe.pull : .zero
        if next != pull { pull = next }
        switch result {
        case .left: return onSidewaysSwipe(true)
        case .right: return onSidewaysSwipe(false)
        case .down where isClosed: open()
        default: return false
        }
        return true
    }

    /// Returns whether letting go did something that was not announced before.
    @discardableResult
    public func swipeEnded(at time: Double = 0, isCancelled: Bool = false) -> Bool {
        if pull != .zero { pull = .zero }
        if swipe.isSideways {
            let velocity = swipe.velocity(at: time)
            swipe = SwipeTracker()
            // Pulled back to where it was, so nothing changes.
            if isCancelled { _ = onSidewaysDrag(0) }
            return onSidewaysDragEnd(isCancelled ? 0 : velocity)
        }
        // The fingers rested without going anywhere, so the pointer counts again.
        let total = swipe.total
        if isPointerInside, hypot(total.width, total.height) < 8 { pointerEntered() }
        return false
    }

    public func open() {
        hoverTask?.cancel()
        expand()
    }

    private func expand() {
        if presentation != .expanded, presentation != .files { onWillOpen() }
        machine.handle(.open)
    }

    public func close() {
        hoverTask?.cancel()
        machine.handle(.close)
    }

    public func setHasActivity(_ isActive: Bool) {
        machine.handle(.activityChanged(isActive: isActive))
    }

    public func setHasAlert(_ isActive: Bool) {
        machine.handle(.alertChanged(isActive: isActive))
        AnnouncementHold.set(isPointerInside && presentation == .peek, by: self)
    }

    public func setHasFiles(_ isPresent: Bool) {
        machine.handle(.filesChanged(isPresent: isPresent))
    }
}
