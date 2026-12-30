import MantleCore
import SwiftUI

/// Light from the selected module, rising from the bottom edge of the panel.
public struct ModuleGlow: View {
    let registry: ModuleRegistry

    public init(registry: ModuleRegistry) { self.registry = registry }

    public var body: some View {
        ZStack {
            if let module = registry.selectedModule as? any GlowingModule, module.hasGlow {
                module.anyGlow.id(module.id).transition(.opacity)
            }
        }
        .animation(.smooth(duration: 0.4), value: registry.selectedModule?.id)
    }
}
