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
            if registry.enabledModules.count > 1 {
                Picker("Module", selection: selection) {
                    ForEach(registry.enabledModules, id: \.id) { module in
                        Image(systemName: module.symbolName)
                            .accessibilityLabel(Text(module.title))
                            .help(Text(module.title))
                            .tag(module.id as String?)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .controlSize(.regular)
                .fixedSize()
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

    private var selection: Binding<String?> {
        Binding { registry.selectedModule?.id } set: { registry.select($0) }
    }
}
