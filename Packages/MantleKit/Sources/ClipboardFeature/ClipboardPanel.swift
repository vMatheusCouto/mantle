import AppKit
import MantleDesign
import SwiftUI

struct ClipboardPanel: View {
    let module: ClipboardModule

    var body: some View {
        if module.history.items.isEmpty {
            PanelMessage("Nothing Copied Yet", symbol: "doc.on.clipboard.fill", detail: "Copied items stay here until you quit Mantle.")
        } else {
            ScrollView(.horizontal) {
                LazyHStack(spacing: 8) {
                    ForEach(module.history.items) { item in
                        ClipboardCard(item: item) { module.copy(item) }
                            .contextMenu {
                                Button("Copy") { module.copy(item) }
                                Button("Delete", role: .destructive) { module.remove(item) }
                                Divider()
                                Button("Clear History", role: .destructive) { module.clear() }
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

private struct ClipboardCard: View {
    let item: ClipboardItem
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            content
                .foregroundStyle(.white)
                .padding(12)
                .frame(width: 124, height: PanelStyle.tileSize, alignment: .topLeading)
                .clipped()
                .tileGlass(interactive: true)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Copies this item")
    }

    @ViewBuilder private var content: some View {
        switch item.content {
        case .text(let text):
            Text(text.prefix(300)).font(.system(size: 12)).lineLimit(4).multilineTextAlignment(.leading)
        case .files(let urls):
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: urls.count > 1 ? "doc.on.doc" : "doc").font(.title3).accessibilityHidden(true)
                (urls.count > 1 ? Text("\(urls.count) files") : Text(verbatim: urls[0].lastPathComponent)).font(.caption)
            }
        case .image(let data):
            ClipboardThumbnail(data: data)
        }
    }
}

/// Decodes a small thumbnail off the main actor.
private struct ClipboardThumbnail: View {
    let data: Data
    @State private var image: CGImage?

    var body: some View {
        ZStack {
            if let image { Image(decorative: image, scale: 2).resizable().scaledToFit() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement()
        .accessibilityLabel("Image")
        .task { image = await Self.thumbnail(data) }
    }

    @concurrent private static func thumbnail(_ data: Data) async -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 240,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
