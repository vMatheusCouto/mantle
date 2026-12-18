import SwiftUI

/// Ordering used when several modules want the compact notch at once.
public enum ActivityPriority: Int, Sendable, Comparable {
    case background = 0
    case normal = 50
    case elevated = 75
    case critical = 100

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// A feature that can contribute content to the notch.
///
/// Modules own their data sources and expose lightweight views. They must
/// never block the main actor; heavy work belongs in their own actors.
@MainActor
public protocol NotchModule: AnyObject, Identifiable where ID == String {
    associatedtype CompactLeading: View
    associatedtype CompactTrailing: View
    associatedtype Expanded: View

    var id: String { get }
    var title: LocalizedStringResource { get }
    var symbolName: String { get }

    /// Non-nil while the module wants the compact notch. Must be observable.
    var compactPriority: ActivityPriority? { get }

    /// Height the expanded view needs, without margins.
    var contentHeight: CGFloat { get }
    /// Whether the module ever shows beside the closed notch.
    var hasCompact: Bool { get }

    @ViewBuilder var compactLeading: CompactLeading { get }
    @ViewBuilder var compactTrailing: CompactTrailing { get }
    @ViewBuilder var expanded: Expanded { get }

    func start()
    func stop()
}

extension NotchModule {
    public var contentHeight: CGFloat { 96 }
    public var hasCompact: Bool { true }
}
