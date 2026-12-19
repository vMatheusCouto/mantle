import MantleCore
import MantleWindow
import ShelfFeature
import SwiftUI

struct NotchRootView: View {
    let model: NotchModel
    let registry: ModuleRegistry
    let shelf: ShelfModule
    let openSettings: () -> Void

    var body: some View {
        NotchSurface(model: model) {
            CompactActivityView(registry: registry, model: model)
        } alert: {
            AlertView(registry: registry)
        } expanded: {
            ExpandedPanelView(registry: registry)
        } tabBar: {
            ModuleTabBar(registry: registry)
        } sideControls: {
            ModuleSideControls(registry: registry)
        }
        .contextMenu {
            Button("Settings…", action: openSettings)
            Divider()
            Button("Quit Mantle") { NSApp.terminate(nil) }
        }
        .dropDestination(for: URL.self) { urls, _ in
            acceptsFiles && shelf.add(urls)
        } isTargeted: { isTargeted in
            guard isTargeted, acceptsFiles else { return }
            registry.select(shelf.id)
            model.open()
        }
        // Known before opening, so the panel opens at its final size.
        .onChange(of: registry.selectedModule?.id, initial: true) {
            model.adopt(registry.selectedModule)
        }
        .onChange(of: registry.selectedModule?.hasSideControls == true, initial: true) { _, hasSideControls in
            withAnimation { model.hasSideControls = hasSideControls }
        }
        .onChange(of: registry.alertingModule?.alertID) { _, id in
            model.setHasAlert(id != nil)
        }
        .onChange(of: registry.activeModule != nil, initial: true) { _, isActive in
            model.setHasActivity(isActive)
        }
    }

    private var acceptsFiles: Bool { registry.enabledModules.contains { $0.id == shelf.id } }
}
