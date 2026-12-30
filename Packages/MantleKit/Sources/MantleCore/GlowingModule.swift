import SwiftUI

/// A module whose open panel is lit from below.
@MainActor
public protocol GlowingModule: NotchModule {
    associatedtype Glow: View
    /// Must be observable.
    var hasGlow: Bool { get }
    /// Fills the panel. The notch fades it into black toward the top.
    @ViewBuilder var glow: Glow { get }
}

extension ModuleRegistry {
    /// Whether the panel in view gives off light.
    public var isGlowing: Bool { (selectedModule as? any GlowingModule)?.hasGlow ?? false }
}

extension GlowingModule {
    public var anyGlow: AnyView { AnyView(glow) }
}
