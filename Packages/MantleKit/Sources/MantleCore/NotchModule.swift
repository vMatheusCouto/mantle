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
    associatedtype Compact: View
    associatedtype Expanded: View

    var id: String { get }
    var title: LocalizedStringResource { get }
    var symbolName: String { get }

    /// Non-nil while the module wants a slot in the compact notch.
    var compactPriority: ActivityPriority? { get }

    @ViewBuilder func compactView() -> Compact
    @ViewBuilder func expandedView() -> Expanded

    func start() async
    func stop() async
}
