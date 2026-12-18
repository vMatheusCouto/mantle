import AppKit
import QuickLookThumbnailing
import SwiftUI

struct ShelfPanel: View {
    let module: ShelfModule

    var body: some View {
        if module.items.isEmpty {
            ContentUnavailableView(
                "Drop Files Here",
                systemImage: "tray.and.arrow.down",
                description: Text("Drag them out again when you need them.")
            )
        } else {
            ScrollView(.horizontal) {
                LazyHStack(spacing: 8) {
                    ForEach(module.items) { item in
                        ShelfTile(item: item)
                            .onDrag { NSItemProvider(object: item.url as NSURL) }
                            .onTapGesture(count: 2) { NSWorkspace.shared.open(item.url) }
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
            .frame(width: 56, height: 56)
            Text(item.url.lastPathComponent)
                .font(.caption2)
                .lineLimit(2)
                .multilineTextAlignment(.center)
        }
        .frame(width: 88, height: 92, alignment: .top)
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
