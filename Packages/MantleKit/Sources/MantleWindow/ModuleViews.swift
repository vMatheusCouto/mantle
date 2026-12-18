import MantleCore
import MantleDesign
import SwiftUI

/// Places a module's compact views on either side of the hardware notch.
public struct CompactActivityView: View {
    let registry: ModuleRegistry
    let model: NotchModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(registry: ModuleRegistry, model: NotchModel) {
        self.registry = registry
        self.model = model
    }

    public var body: some View {
        ZStack {
            if let module = registry.activeModule {
                HStack(spacing: model.geometry.notchRect.width) {
                    module.anyCompactLeading.frame(width: model.compactSlotWidth)
                    module.anyCompactTrailing
                        .minimumScaleFactor(0.7)
                        .frame(width: model.compactSlotWidth)
                }
                .font(.system(size: 12, weight: .semibold))
                .id(module.id)
                .transition(.notchSwap(reduceMotion: reduceMotion))
            }
        }
        .animation(Motion.resolved(Motion.content, reduceMotion: reduceMotion), value: registry.activeModule?.id)
    }
}

/// Content of the expanded panel.
public struct ExpandedPanelView: View {
    let registry: ModuleRegistry
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(registry: ModuleRegistry) { self.registry = registry }

    public var body: some View {
        ZStack {
            if let module = registry.selectedModule {
                module.anyExpanded
                    .id(module.id)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .transition(.notchSwap(reduceMotion: reduceMotion))
            } else {
                ContentUnavailableView("No Modules Enabled", systemImage: "rectangle.topthird.inset.filled")
            }
        }
        .animation(Motion.resolved(Motion.content, reduceMotion: reduceMotion), value: registry.selectedModule?.id)
    }
}

/// Floating glass capsule below the panel that switches modules.
public struct ModuleTabBar: View {
    let registry: ModuleRegistry
    @Namespace private var selection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(registry: ModuleRegistry) { self.registry = registry }

    public var body: some View {
        let modules = registry.enabledModules
        let selected = registry.selectedModule?.id
        if modules.count > 1 {
            HStack(spacing: 0) {
                ForEach(modules, id: \.id) { module in
                    tab(for: module, isSelected: module.id == selected)
                }
            }
            .padding(4)
            // The tint keeps white symbols readable over bright windows.
            .glassEffect(.clear.tint(.black.opacity(0.12)).interactive(), in: .capsule)
            .animation(Motion.resolved(Motion.compact, reduceMotion: reduceMotion), value: selected)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Modules")
        }
    }

    private func tab(for module: any NotchModule, isSelected: Bool) -> some View {
        Button { registry.select(module.id) } label: {
            Image(systemName: module.symbolName)
                .symbolVariant(.fill)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.white.opacity(isSelected ? 1 : 0.65))
                .frame(width: 42, height: 32)
                .background {
                    if isSelected {
                        Capsule().fill(.white.opacity(0.22)).matchedGeometryEffect(id: "selection", in: selection)
                    }
                }
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .help(Text(module.title))
        .accessibilityLabel(Text(module.title))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
