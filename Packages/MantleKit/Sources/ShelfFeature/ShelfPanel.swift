import AppKit
import MantleDesign
import SwiftUI

struct ShelfPanel: View {
    let module: ShelfModule
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if module.items.isEmpty {
            PanelMessage("Drop Files Here", symbol: "tray.and.arrow.down.fill", detail: "Drag them out again when you need them.")
        } else {
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 8) {
                        ForEach(module.items) { ShelfTile(module: module, item: $0) }
                    }
                }
                .scrollIndicators(.never)
                .scrollClipDisabled()
                .onChange(of: module.items.map(\.id)) { old, new in
                    // The list holds on to what was in view, which leaves new files out of sight.
                    guard new.count > old.count, let first = new.first, first != old.first else { return }
                    func reveal() {
                        withAnimation(Motion.resolved(Motion.selection, reduceMotion: reduceMotion)) { proxy.scrollTo(first, anchor: .leading) }
                    }
                    reveal()
                    // On a busy Mac the new tile may not be laid out yet, and the first try does nothing.
                    Task {
                        try? await Task.sleep(for: .milliseconds(120))
                        if module.items.first?.id == first { reveal() }
                    }
                }
            }
            .frame(height: PanelStyle.tileSize)
            .onDisappear { module.selection.clear() }
            .panelHeader { count } trailing: { buttons }
        }
    }

    private var count: some View {
        let selected = module.selectedItems.count
        return Group {
            if selected == 0 { Text("\(module.items.count) files") } else { Text("\(selected) selected") }
        }
        .font(PanelStyle.title)
        .foregroundStyle(.white)
        .minimumScaleFactor(0.75)
        .contentTransition(.numericText())
    }

    @ViewBuilder private var buttons: some View {
        let selected = module.selectedItems
        let hasAll = selected.count == module.items.count
        HeaderButton(hasAll ? "Deselect All" : "Select All", symbol: hasAll ? "checkmark.circle.fill" : "checkmark.circle") {
            if hasAll { module.selection.clear() } else { module.selectAll() }
        }
        HeaderButton(selected.isEmpty ? "Clear" : "Remove", symbol: "trash") {
            if selected.isEmpty { module.removeAll() } else { module.remove(selected) }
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
        ForEach(FileAction.available(for: targets.map(\.url)) + [.copyPath], id: \.self) { action in
            Button(action.title) { module.perform(action, on: targets.map(\.url)) }
        }
        Divider()
        Button("Remove from File Dock") { module.remove(targets) }
    }

    private func open() {
        for target in module.targets(of: item) { NSWorkspace.shared.open(target.url) }
    }
}
