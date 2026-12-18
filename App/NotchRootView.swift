import MantleCore
import MantleWindow
import ShelfFeature
import SwiftUI

struct NotchRootView: View {
    let model: NotchModel
    let registry: ModuleRegistry
    let shelf: ShelfModule

    var body: some View {
        NotchSurface(model: model) {
            CompactActivityView(registry: registry, model: model)
        } expanded: {
            ExpandedPanelView(registry: registry, model: model)
        }
        .dropDestination(for: URL.self) { urls, _ in
            acceptsFiles && shelf.add(urls)
        } isTargeted: { isTargeted in
            guard isTargeted, acceptsFiles else { return }
            registry.select(shelf.id)
            model.open()
        }
        // Known before opening, so the panel opens at its final size.
        .onChange(of: registry.selectedModule?.showsTabs ?? true, initial: true) { _, showsTabs in
            model.moduleShowsTabs = showsTabs
        }
        .onChange(of: registry.activeModule != nil, initial: true) { _, isActive in
            model.setHasActivity(isActive)
        }
    }

    private var acceptsFiles: Bool { registry.enabledModules.contains { $0.id == shelf.id } }
}
