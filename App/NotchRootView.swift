import MantleCore
import MantleDesign
import MantleWindow
import ShelfFeature
import SwiftUI

struct NotchRootView: View {
    let model: NotchModel
    let registry: ModuleRegistry
    let shelf: ShelfModule
    let openSettings: () -> Void
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        NotchSurface(model: model, isGlowing: registry.isGlowing) {
            CompactActivityView(registry: registry, model: model)
        } alert: {
            AlertView(registry: registry)
        } expanded: {
            ExpandedPanelView(registry: registry)
        } tabBar: {
            ModuleTabBar(registry: registry, drop: model.drop)
        } sideControls: {
            ModuleSideControls(registry: registry)
        } glow: {
            ModuleGlow(registry: registry)
        }
        .contextMenu {
            Button("Settings…", action: openSettings)
            Divider()
            Button("Quit Mantle") { NSApp.terminate(nil) }
        }
        .onDrop(of: [.fileURL], delegate: FileDropDelegate(
            model: model,
            canvasWidth: NotchScreenCoordinator.canvasSize.width,
            acceptsFiles: acceptsFiles,
            receive: receive
        ))
        .onAppear {
            model.onSidewaysSwipe = swipe
            model.onWillOpen = { [registry, unowned model] in
                registry.prepareToOpen()
                model.adopt(registry.selectedModule)
            }
            // Open, only the panel in view answers, so nothing changes out of sight.
            model.onSidewaysDrag = { [registry] in (registry.selectedModule as? any SwipeNavigable)?.drag(to: $0) ?? false }
            model.onSidewaysDragEnd = { [registry] in (registry.selectedModule as? any SwipeNavigable)?.endDrag(velocity: $0) ?? false }
        }
        .onChange(of: acceptsFiles, initial: true) { model.drop.isEnabled = acceptsFiles }
        .onChange(of: model.drop.isNear) { _, isNear in
            guard isNear else { return }
            model.drop.destinations = FileSender.destinations(for: [], actions: shelf.actions(for: []))
            Task { await FilePreview.warmUp() }
        }
        .onChange(of: shelf.draggedFiles) { _, files in
            guard !files.isEmpty else { return model.drop.end() }
            model.drop.destinations = FileSender.destinations(for: files, actions: shelf.actions(for: files))
            model.drop.beginFromDock()
        }
        .onChange(of: model.drop.isActive) { _, isActive in
            model.setHasFiles(isActive)
            if isActive { showFiles() }
        }
        // Known before opening, so the panel opens at its final size.
        .onChange(of: registry.selectedModule?.id, initial: true) {
            model.adopt(registry.selectedModule)
        }
        .onChange(of: model.presentation) { old, _ in
            if old == .expanded { registry.didClose() }
        }
        .onChange(of: registry.selectedModule?.hasSideControls == true, initial: true) { _, hasSideControls in
            withAnimation { model.hasSideControls = hasSideControls }
        }
        .onChange(of: registry.alertingModule?.alertHeight, initial: true) { _, height in
            // Keeps its height on the way out.
            if let height { model.alertHeight = height }
        }
        .onChange(of: registry.alertingModule?.alertID) { _, id in
            model.setHasAlert(id != nil)
        }
        .onChange(of: registry.activeModule != nil, initial: true) { _, isActive in
            model.setHasActivity(isActive)
        }
    }

    private func swipe(forward: Bool) -> Bool {
        registry.enabledModules.lazy.compactMap { $0 as? any SwipeNavigable }.first?.swipe(forward: forward) ?? false
    }

    private func showFiles() {
        Task {
            var files = NSPasteboard.draggedFiles
            // Access can arrive a moment after the files do.
            for _ in 0..<20 where !files.allSatisfy({ FileManager.default.isReadableFile(atPath: $0.path) }) {
                try? await Task.sleep(for: .milliseconds(50))
                guard model.drop.isActive else { return }
                files = NSPasteboard.draggedFiles
            }
            guard let first = files.first else { return }
            let accepting = FileSender.destinations(for: files, actions: shelf.actions(for: files))
            if accepting.map(\.id) != model.drop.destinations.map(\.id) { model.drop.destinations = accepting }
            let title = files.count > 1 ? String(localized: "\(files.count) files") : first.lastPathComponent
            let size = CGSize(width: FileDropModel.width, height: model.geometry.notchRect.height + FileDropModel.height)
            let preview = await FilePreview.load(files, title: title, size: size, scale: displayScale)
            if model.drop.isActive { model.drop.preview = preview }
        }
    }

    private func receive(_ urls: [URL], target: FileDropModel.Target) {
        switch target {
        case .keep:
            shelf.add(urls)
            registry.select(shelf.id)
        case .send(let index):
            guard model.drop.destinations.indices.contains(index) else { return }
            let destination = model.drop.destinations[index]
            guard let action = FileAction(rawValue: destination.id) else { return FileSender.send(urls, to: destination) }
            if action != .copyPath, action != .install { registry.select(shelf.id) }
            shelf.perform(action, on: urls)
        }
    }

    private var acceptsFiles: Bool { registry.enabledModules.contains { $0.id == shelf.id } }
}
