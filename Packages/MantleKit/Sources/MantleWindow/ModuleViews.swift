import MantleCore
import SwiftUI

/// Places a module's compact views on either side of the hardware notch.
public struct CompactActivityView: View {
    let registry: ModuleRegistry
    let model: NotchModel

    public init(registry: ModuleRegistry, model: NotchModel) {
        self.registry = registry
        self.model = model
    }

    public var body: some View {
        if let module = registry.activeModule {
            HStack(spacing: model.geometry.notchRect.width) {
                module.anyCompactLeading.frame(width: model.compactSlotWidth)
                module.anyCompactTrailing
                    .minimumScaleFactor(0.7)
                    .frame(width: model.compactSlotWidth)
            }
            .font(.system(size: 12, weight: .semibold))
            .id(module.id)
            .transition(.opacity)
        }
    }
}

/// Tab strip and content of the expanded panel.
public struct ExpandedPanelView: View {
    let registry: ModuleRegistry

    public init(registry: ModuleRegistry) { self.registry = registry }

    public var body: some View {
        let selected = registry.selectedModule
        VStack(spacing: 8) {
            HStack(spacing: 4) {
                ForEach(registry.enabledModules, id: \.id) { module in
                    let isSelected = module.id == selected?.id
                    Button { registry.select(module.id) } label: {
                        Image(systemName: module.symbolName)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(isSelected ? .primary : .secondary)
                            .frame(width: 32, height: 22)
                            .background(.white.opacity(isSelected ? 0.15 : 0), in: .capsule)
                            .contentShape(.capsule)
                    }
                    .buttonStyle(.plain)
                    .help(Text(module.title))
                    .accessibilityLabel(Text(module.title))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
                Spacer()
            }
            if let selected {
                selected.anyExpanded
                    .id(selected.id)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ContentUnavailableView("No Modules Enabled", systemImage: "rectangle.topthird.inset.filled")
            }
        }
    }
}
