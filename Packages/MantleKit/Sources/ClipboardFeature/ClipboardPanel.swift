import AppKit
import SwiftUI

struct ClipboardPanel: View {
    let module: ClipboardModule

    var body: some View {
        if module.history.items.isEmpty {
            ContentUnavailableView(
                "Nothing Copied Yet",
                systemImage: "doc.on.clipboard",
                description: Text("Items you copy appear here until you quit Mantle.")
            )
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
        }
    }
}

private struct ClipboardCard: View {
    let item: ClipboardItem
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            content
                .padding(8)
                .frame(width: 120, height: 88, alignment: .topLeading)
                .background(.white.opacity(0.1), in: .rect(cornerRadius: 12))
                .clipShape(.rect(cornerRadius: 12))
                .contentShape(.rect(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Copies this item")
    }

    @ViewBuilder private var content: some View {
        switch item.content {
        case .text(let text):
            Text(text.prefix(300)).font(.caption).multilineTextAlignment(.leading)
        case .files(let urls):
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: urls.count > 1 ? "doc.on.doc" : "doc").font(.title3)
                Text(urls.count > 1 ? "\(urls.count) files" : urls[0].lastPathComponent).font(.caption)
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
