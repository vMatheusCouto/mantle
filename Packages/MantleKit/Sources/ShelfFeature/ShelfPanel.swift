import AppKit
import MantleDesign
import QuickLookThumbnailing
import SwiftUI

struct ShelfPanel: View {
    let module: ShelfModule

    var body: some View {
        if module.items.isEmpty {
            PanelMessage("Drop Files Here", symbol: "tray.and.arrow.down.fill", detail: "Drag them out again when you need them.")
        } else {
            ScrollView(.horizontal) {
                LazyHStack(spacing: 8) {
                    ForEach(module.items) { item in
                        ShelfTile(item: item)
                            .onDrag { NSItemProvider(object: item.url as NSURL) }
                            .onTapGesture(count: 2) { NSWorkspace.shared.open(item.url) }
                            .accessibilityAddTraits(.isButton)
                            .accessibilityAction { NSWorkspace.shared.open(item.url) }
                            .contextMenu {
                                Button("Open") { NSWorkspace.shared.open(item.url) }
                                Button("Show in Finder") {
                                    NSWorkspace.shared.activateFileViewerSelecting([item.url])
                                }
                                ShareLink(item: item.url)
                                Divider()
                                Button("Remove from File Dock") { module.remove(item) }
                                Button("Remove All") { module.removeAll() }
                            }
                    }
                }
            }
            .scrollIndicators(.never)
            .scrollClipDisabled()
            .frame(height: PanelStyle.tileSize)
        }
    }
}

private struct ShelfTile: View {
    let item: ShelfItem
    @State private var thumbnail: CGImage?
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        VStack(spacing: 4) {
            Group {
                if let thumbnail {
                    Image(decorative: thumbnail, scale: displayScale).resizable()
                } else {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path)).resizable()
                }
            }
            .scaledToFit()
            .frame(width: 48, height: 48)
            .accessibilityHidden(true)
            Text(item.url.lastPathComponent)
                .font(PanelStyle.caption)
                .foregroundStyle(.white)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .padding(8)
        .frame(width: PanelStyle.tileSize, height: PanelStyle.tileSize)
        .tileGlass(interactive: true)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .task(id: item.url) {
            let request = QLThumbnailGenerator.Request(
                fileAt: item.url,
                size: CGSize(width: 56, height: 56),
                scale: displayScale,
                representationTypes: .thumbnail
            )
            thumbnail = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).cgImage
        }
    }
}
