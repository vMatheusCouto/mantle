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
    let model: NotchModel

    public init(registry: ModuleRegistry, model: NotchModel) {
        self.registry = registry
        self.model = model
    }

    public var body: some View {
        let selected = registry.selectedModule
        VStack(spacing: 8) {
            if hasTabs, model.showsTabs {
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
                .transition(.opacity)
            }
            if let selected {
                selected.anyExpanded
                    .id(selected.id)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ContentUnavailableView("No Modules Enabled", systemImage: "rectangle.topthird.inset.filled")
            }
        }
        .overlay(alignment: .topTrailing) {
            if hasTabs, !model.moduleShowsTabs {
                // Sits in the black area beside the hardware notch.
                let height = model.geometry.notchRect.height
                Button("Modules", systemImage: "square.grid.2x2", action: model.toggleTabs)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: height)
                    .contentShape(.rect)
                    .help("Show modules")
                    .offset(y: -(height + NotchModel.topMargin))
            }
        }
    }

    private var hasTabs: Bool { registry.enabledModules.count > 1 }

    private var selection: Binding<String?> {
        Binding { registry.selectedModule?.id } set: { registry.select($0) }
    }
}
