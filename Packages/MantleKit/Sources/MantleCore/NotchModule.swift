import SwiftUI

/// Ordering used when several modules want the compact notch at once.
public enum ActivityPriority: Int, Sendable, Comparable {
    case background = 0
    case normal = 50
    case elevated = 75
    case critical = 100
    /// Answers something the person just did.
    case immediate = 120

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
    associatedtype Alert: View = EmptyView
    associatedtype SideControls: View = EmptyView

    var id: String { get }
    var title: LocalizedStringResource { get }
    var symbolName: String { get }

    /// Non-nil while the module wants the compact notch. Must be observable.
    var compactPriority: ActivityPriority? { get }

    /// Height the expanded view needs, without margins.
    var contentHeight: CGFloat { get }
    /// Whether the module ever shows beside the closed notch.
    var hasCompact: Bool { get }
    /// Whether the module has a tab in the expanded panel.
    var hasPanel: Bool { get }
    /// Whether the module stays off until the user turns it on.
    var isOptIn: Bool { get }

    @ViewBuilder var compactLeading: CompactLeading { get }
    @ViewBuilder var compactTrailing: CompactTrailing { get }
    @ViewBuilder var expanded: Expanded { get }

    /// Non-nil while the module wants a short expanded event, shown without
    /// tabs. The module decides when it ends. Must be observable.
    var alertID: String? { get }
    @ViewBuilder var alert: Alert { get }
    /// Height the event needs below the notch. Must be observable.
    var alertHeight: CGFloat { get }
    /// Whether the module ever shows such an event.
    var hasAlerts: Bool { get }

    /// Whether `sideControls` has something to show. Must be observable.
    var hasSideControls: Bool { get }
    /// Floats left of the expanded panel while the module is selected.
    @ViewBuilder var sideControls: SideControls { get }

    func start()
    func stop()
}

extension NotchModule {
    public var contentHeight: CGFloat { 96 }
    public var hasCompact: Bool { true }
    public var hasPanel: Bool { true }
    public var isOptIn: Bool { false }
    public var alertID: String? { nil }
    public var alertHeight: CGFloat { NotchModel.alertHeight }
    public var hasAlerts: Bool { Alert.self != EmptyView.self }
    public var hasSideControls: Bool { false }
}

extension NotchModule where Alert == EmptyView {
    public var alert: EmptyView { EmptyView() }
}

extension NotchModule where SideControls == EmptyView {
    public var sideControls: EmptyView { EmptyView() }
}
