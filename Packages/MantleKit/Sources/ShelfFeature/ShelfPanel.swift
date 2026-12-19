import AppKit
import MantleDesign
import SwiftUI

struct ShelfPanel: View {
    let module: ShelfModule

    var body: some View {
        VStack(spacing: PanelStyle.headerSpacing) {
            if module.items.isEmpty {
                PanelMessage("Drop Files Here", symbol: "tray.and.arrow.down.fill", detail: "Drag them out again when you need them.")
            } else {
                header
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 8) {
                        ForEach(module.items) { ShelfTile(module: module, item: $0) }
                    }
                }
                .scrollIndicators(.never)
                .scrollClipDisabled()
                .frame(height: PanelStyle.tileSize)
                .onDisappear { module.selection.clear() }
            }
        }
    }

    private var header: some View {
        let selected = module.selectedItems
        return PanelHeader {
            Group {
                if selected.isEmpty { Text("\(module.items.count) files") } else { Text("\(selected.count) selected") }
            }
            .font(PanelStyle.title)
            .foregroundStyle(.white)
            .contentTransition(.numericText())
        } trailing: {
            if selected.count == module.items.count {
                Button("Deselect All") { module.selection.clear() }
            } else {
                Button("Select All") { module.selectAll() }
            }
            if selected.isEmpty {
                Button("Clear") { module.removeAll() }
            } else {
                Button("Remove") { module.remove(selected) }
            }
        }
    }
}

private struct ShelfTile: View {
    let module: ShelfModule
    let item: ShelfItem
    @State private var isHovered = false

    var body: some View {
        let isSelected = module.selection.ids.contains(item.id)
        ThumbnailTile(.file(item.url), name: item.url.lastPathComponent)
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: PanelStyle.tileRadius, style: .continuous).fill(.black.opacity(0.3))
                }
            }
            .overlay(alignment: .topTrailing) {
                // The empty circle says the tile can be selected.
                if isSelected || isHovered || !module.selection.ids.isEmpty { mark(isSelected: isSelected) }
            }
            .overlay {
                FileDragSource {
                    module.beginDrag(of: item)
                } onDragEnd: {
                    module.draggedFiles = []
                } onClick: { modifiers, count in
                    module.click(item, extending: modifiers.contains(.shift))
                    // The first click of the two changed the selection; this put it back.
                    if count == 2 { NSWorkspace.shared.open(item.url) }
                }
            }
            .onHover { isHovered = $0 }
            .contextMenu { menu }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { open() }
            .accessibilityAction(named: isSelected ? "Deselect" : "Select") { module.click(item) }
    }

    private func mark(isSelected: Bool) -> some View {
        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
            .symbolRenderingMode(.palette)
            .foregroundStyle(.white, Color.accentColor)
            .font(.system(size: 18, weight: .medium))
            .shadow(color: .black.opacity(0.4), radius: 2)
            .padding(7)
            .accessibilityHidden(true)
    }

    @ViewBuilder private var menu: some View {
        let targets = module.targets(of: item)
        Button("Open") { open() }
        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting(targets.map(\.url)) }
        ShareLink(items: targets.map(\.url))
        Divider()
        Button("Remove from File Dock") { module.remove(targets) }
    }

    private func open() {
        for target in module.targets(of: item) { NSWorkspace.shared.open(target.url) }
    }
}
