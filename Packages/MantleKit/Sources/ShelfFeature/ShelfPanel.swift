import AppKit
import MantleDesign
import SwiftUI

struct ShelfPanel: View {
    let module: ShelfModule

    var body: some View {
        if module.items.isEmpty {
            PanelMessage("Drop Files Here", symbol: "tray.and.arrow.down.fill", detail: "Drag them out again when you need them.")
        } else {
            ScrollView(.horizontal) {
                LazyHStack(spacing: 8) {
                    ForEach(module.items) { tile(for: $0) }
                }
            }
            .scrollIndicators(.never)
            .scrollClipDisabled()
            .frame(height: PanelStyle.tileSize)
            .onDisappear { module.selection.clear() }
        }
    }

    private func tile(for item: ShelfItem) -> some View {
        let isSelected = module.selection.ids.contains(item.id)
        return ThumbnailTile(.file(item.url), name: item.url.lastPathComponent)
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: PanelStyle.tileRadius, style: .continuous)
                        .strokeBorder(Color.accentColor, lineWidth: 3)
                }
            }
            .overlay {
                FileDragSource {
                    if !module.selection.ids.contains(item.id) { module.click(item) }
                    return module.targets(of: item).map(\.url)
                } onClick: { modifiers, count in
                    if count == 2 { open(item) } else {
                        module.click(item, command: modifiers.contains(.command), shift: modifiers.contains(.shift))
                    }
                }
            }
            .contextMenu { menu(for: item) }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { open(item) }
            .accessibilityAction(named: isSelected ? "Deselect" : "Select") { module.click(item, command: true) }
    }

    @ViewBuilder private func menu(for item: ShelfItem) -> some View {
        let targets = module.targets(of: item)
        Button("Open") { open(item) }
        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting(targets.map(\.url)) }
        ShareLink(items: targets.map(\.url))
        Divider()
        Button("Select All") { module.selectAll() }
        Divider()
        Button("Remove from File Dock") { module.remove(targets) }
        Button("Remove All") { module.removeAll() }
    }

    private func open(_ item: ShelfItem) {
        for target in module.targets(of: item) { NSWorkspace.shared.open(target.url) }
    }
}
