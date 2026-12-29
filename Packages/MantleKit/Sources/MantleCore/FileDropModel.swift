import CoreGraphics
import Observation

/// What a dragged file looks like, drawn across the notch.
public struct FilePreview: Sendable {
    public let title: String
    public let isSeveral: Bool
    /// Fills the notch, already blurred toward the bottom.
    public let image: CGImage?
    /// Shown on top for files without a picture.
    public let icon: CGImage?

    public init(title: String, isSeveral: Bool = false, image: CGImage?, icon: CGImage?) {
        self.title = title
        self.isSeveral = isSeveral
        self.image = image
        self.icon = icon
    }
}

/// Follows files dragged to the notch on one display: letting go on the notch
/// keeps them, and letting go on the bar below sends them. Nothing moves or
/// changes size on the way, so people can aim.
@MainActor
@Observable
public final class FileDropModel {
    public enum Target: Sendable, Equatable {
        case keep
        /// An index into `destinations`.
        case send(Int)

        public var sends: Bool { self != .keep }
    }

    /// An app that files can be sent with, or something done to them here.
    public struct Destination: Sendable, Identifiable {
        /// Size of the icon, in points.
        public static let iconSide: CGFloat = 20

        public let id: String
        public let title: String
        public let icon: CGImage?
        /// Drawn if there is no icon.
        public let symbol: String?

        public init(id: String, title: String, icon: CGImage?, symbol: String? = nil) {
            self.id = id
            self.title = title
            self.icon = icon
            self.symbol = symbol
        }
    }

    public nonisolated static let width: CGFloat = 340
    /// Height below the hardware notch.
    public nonisolated static let height: CGFloat = 140
    public nonisolated static let barHeight: CGFloat = 46
    static let destinationWidth: CGFloat = 66

    /// Files are close, so what they need can be built before anything moves.
    public private(set) var isNear = false
    /// Files are at the notch, which shows them.
    public private(set) var isActive = false
    public private(set) var target = Target.keep
    public var preview: FilePreview?
    public var destinations: [Destination] = []
    public var barWidth: CGFloat { max(CGFloat(destinations.count), 1) * Self.destinationWidth + 8 }
    /// Files are dragged out of the File Dock, so the tabs offer to send them.
    public private(set) var isFromDock = false
    /// Set while another app drags files, as opposed to the File Dock.
    @ObservationIgnored public private(set) var isFromOutside = false
    @ObservationIgnored public var isEnabled = true
    @ObservationIgnored private var endTask: Task<Void, Never>?

    public init() {}

    /// - Parameters:
    ///   - location: From the middle of the top edge of the screen, downward.
    ///   - closed: Size of the closed notch.
    ///   - notchHeight: Height of the hardware notch.
    ///   - isReadable: Whether the files reached the notch. Only then does
    ///     macOS let their contents be read, so only then does it open.
    public func moved(to location: CGPoint, closed: CGSize, notchHeight: CGFloat, isReadable: Bool) {
        guard isEnabled else { return }
        endTask?.cancel()
        let area = isActive
            ? CGSize(width: Self.width, height: notchHeight + Self.height + NotchModel.tabBarSpacing + Self.barHeight)
            : closed
        let distance = hypot(max(abs(location.x) - area.width / 2, 0), max(location.y - area.height, 0))
        // Leaves later than it enters, so the edge never flickers.
        let isNear = distance < 220
        if isNear != self.isNear { self.isNear = isNear }
        guard distance < 44 else {
            if isActive { isActive = false }
            return
        }
        if !isActive, isReadable {
            target = .keep
            preview = nil
            isActive = true
        }
        guard isActive else { return }
        aim(at: location, below: notchHeight + Self.height + NotchModel.tabBarSpacing / 2)
    }

    /// Follows files from the File Dock over the open panel.
    public func movedFromDock(to location: CGPoint, panelHeight: CGFloat) {
        aim(at: location, below: panelHeight + NotchModel.tabBarSpacing / 2)
    }

    private func aim(at location: CGPoint, below line: CGFloat) {
        let last = max(destinations.count - 1, 0)
        let column = Int(((location.x / barWidth + 0.5) * CGFloat(last + 1)).rounded(.down))
        let next: Target = location.y > line && !destinations.isEmpty ? .send(min(max(column, 0), last)) : .keep
        if next != target { target = next }
    }

    /// The files were let go. Returns what to do with them.
    public func dropped() -> Target {
        let target = target
        end()
        return target
    }

    public func beginFromDock() {
        endTask?.cancel()
        target = .keep
        isFromDock = true
    }

    /// The files left the notch, though they may come back.
    public func exited() {
        if isFromDock, !isActive { target = .keep } else { end(after: .milliseconds(500)) }
    }

    public func end(after delay: Duration) {
        endTask?.cancel()
        endTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            self?.end()
        }
    }

    /// The target stays until the next drag, so the notch closes as it was.
    public func end() {
        endTask?.cancel()
        isFromOutside = false
        if isFromDock { isFromDock = false }
        if isActive { isActive = false }
        if isNear { isNear = false }
    }

    public func followsOutsideDrag() { isFromOutside = true }
}
