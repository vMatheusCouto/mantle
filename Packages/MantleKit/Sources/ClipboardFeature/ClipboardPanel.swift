import AppKit
import MantleDesign
import SwiftUI

struct ClipboardPanel: View {
    @Bindable var module: ClipboardModule

    var body: some View {
        VStack(spacing: ClipboardModule.sectionSpacing) {
            Picker("Section", selection: $module.section) {
                ForEach(module.sections, id: \.self) { section in
                    switch section {
                    case .text: Text("Text").tag(section)
                    case .images: Text("Images").tag(section)
                    case .files: Text("Files").tag(section)
                    }
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .frame(height: ClipboardModule.sectionHeight)
            content
        }
    }

    @ViewBuilder private var content: some View {
        let items = module.items
        if items.isEmpty {
            PanelMessage("Nothing Copied Yet", symbol: "doc.on.clipboard.fill", detail: "Copied items stay here until you quit Mantle.")
        } else {
            ScrollView(.horizontal) {
                LazyHStack(spacing: 8) {
                    ForEach(items) { item in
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
            // A new section starts at its most recent item.
            .id(module.section)
        }
    }
}

private struct ClipboardCard: View {
    let item: ClipboardItem
    let action: () -> Void

    var body: some View {
        Button(action: action) { content }
            .buttonStyle(PressButtonStyle())
            .accessibilityHint("Copies this item")
    }

    @ViewBuilder private var content: some View {
        switch item.content {
        case .text(let text):
            Text(text.prefix(300))
                .font(.system(size: 12))
                .lineLimit(4)
                .multilineTextAlignment(.leading)
                .foregroundStyle(.white)
                .padding(12)
                .frame(width: 124, height: PanelStyle.tileSize, alignment: .topLeading)
                .clipped()
                .tileGlass(interactive: true)
                .contentShape(.rect)
        case .files(let urls):
            ThumbnailTile(.file(urls[0]), name: urls.count > 1 ? String(localized: "\(urls.count) files") : urls[0].lastPathComponent)
        case .image(let data):
            ThumbnailTile(.image(data), name: nil)
                .accessibilityLabel("Image")
        }
    }
}
