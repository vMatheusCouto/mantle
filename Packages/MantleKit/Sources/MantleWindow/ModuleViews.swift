import MantleCore
import MantleDesign
import SwiftUI

/// Places a module's compact views on either side of the hardware notch.
public struct CompactActivityView: View {
    let registry: ModuleRegistry
    let model: NotchModel
    @State private var leadingWidth: CGFloat = 0
    @State private var trailingWidth: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(registry: ModuleRegistry, model: NotchModel) {
        self.registry = registry
        self.model = model
    }

    public var body: some View {
        ZStack {
            if let module = registry.activeModule {
                HStack(spacing: 0) {
                    module.anyCompactLeading
                        .font(.system(size: 15, weight: .semibold))
                        .fixedSize()
                        .onGeometryChange(for: CGFloat.self, of: \.size.width) { leadingWidth = $0 }
                    Spacer(minLength: 0)
                    module.anyCompactTrailing
                        .font(.system(size: 13, weight: .semibold))
                        .fixedSize()
                        .onGeometryChange(for: CGFloat.self, of: \.size.width) { trailingWidth = $0 }
                }
                .foregroundStyle(.white)
                .padding(.horizontal, NotchModel.compactMargin)
                .id(module.id)
                .transition(.notchSwap(reduceMotion: reduceMotion))
            }
        }
        .animation(Motion.resolved(Motion.content, reduceMotion: reduceMotion), value: registry.activeModule?.id)
        .animation(Motion.resolved(Motion.compact, reduceMotion: reduceMotion), value: model.compactSlotWidth)
        .onChange(of: [leadingWidth, trailingWidth]) {
            model.fitCompact(leading: leadingWidth, trailing: trailingWidth)
        }
    }
}

/// A short event from a module, such as a device that just connected.
public struct AlertView: View {
    let registry: ModuleRegistry

    public init(registry: ModuleRegistry) { self.registry = registry }

    public var body: some View {
        if let module = registry.alertingModule { module.anyAlert.id(module.alertID) }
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
    let drop: FileDropModel?
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// - Parameter drop: Turns the tabs into ways to send files picked up in the File Dock.
    public init(registry: ModuleRegistry, drop: FileDropModel? = nil) {
        self.registry = registry
        self.drop = drop
    }

    public var body: some View {
        let sharing = drop.flatMap { $0.isFromDock && !$0.destinations.isEmpty ? $0 : nil }
        let modules = registry.panelModules
        let selected = registry.selectedModule?.id
        if modules.count > 1 || sharing != nil {
            ZStack {
                HStack(spacing: 0) {
                    ForEach(modules, id: \.id) { module in
                        tab(for: module, isSelected: module.id == selected)
                    }
                }
                .selectionCapsule(
                    index: modules.firstIndex { $0.id == selected },
                    count: modules.count,
                    opacity: contrast == .increased ? 0.4 : 0.22
                )
                .fixedSize()
                .opacity(sharing == nil ? 1 : 0)
                if let drop {
                    DestinationRow(drop: drop)
                        .frame(width: drop.barWidth, height: FileDropModel.barHeight)
                        .opacity(sharing == nil ? 0 : 1)
                        .accessibilityHidden(sharing == nil)
                }
            }
            .frame(
                width: sharing?.barWidth ?? CGFloat(modules.count) * Self.tabSize.width + 8,
                height: sharing == nil ? NotchModel.tabBarHeight : FileDropModel.barHeight
            )
            .clipShape(.capsule)
            // The tint keeps white symbols readable over bright windows.
            .glassEffect(.clear.tint(.black.opacity(0.12)).interactive(), in: .capsule)
            .background { if sharing != nil { DropCatcher() } else { nearMisses(modules) } }
            .animation(Motion.resolved(Motion.compact, reduceMotion: reduceMotion), value: selected)
            .animation(Motion.resolved(Motion.compact, reduceMotion: reduceMotion), value: sharing != nil)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Modules")
        }
    }

    /// A click just beside the tabs picks the nearest one, instead of going to
    /// the app behind.
    private func nearMisses(_ modules: [any NotchModule]) -> some View {
        Rectangle().fill(.black.opacity(0.02))
            .contentShape(.rect)
            .onTapGesture { location in
                let index = Int(((location.x - Self.reach - 4) / Self.tabSize.width).rounded(.down))
                registry.select(modules[min(max(index, 0), modules.count - 1)].id)
            }
            .padding(-Self.reach)
            .accessibilityHidden(true)
    }

    private static let reach = NotchModel.tabBarSpacing
    private static let tabSize = CGSize(width: 42, height: 32)

    private func tab(for module: any NotchModule, isSelected: Bool) -> some View {
        Button { registry.select(module.id) } label: {
            Image(systemName: module.symbolName)
                .symbolVariant(.fill)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.white.opacity(isSelected || contrast == .increased ? 1 : 0.65))
                .frame(width: Self.tabSize.width, height: Self.tabSize.height)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .help(Text(module.title))
        .accessibilityLabel(Text(module.title))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Controls of the selected module that float beside the panel.
public struct ModuleSideControls: View {
    let registry: ModuleRegistry

    public init(registry: ModuleRegistry) { self.registry = registry }

    public var body: some View {
        if let module = registry.selectedModule { module.anySideControls.id(module.id) }
    }
}
