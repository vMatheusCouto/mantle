import AppKit
import MantleCore
import MantleDesign
import SwiftUI

struct ClipboardPanel: View {
    let module: ClipboardModule
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isScrolled = false

    var body: some View {
        VStack(spacing: PanelStyle.headerSpacing) {
            header
            content.frame(height: PanelStyle.tileSize)
        }
        .onChange(of: module.highlighted) { announceHighlight() }
    }

    private var header: some View {
        PanelHeader {
            ForEach(module.sections, id: \.self) { SectionButton(module: module, section: $0) }
        } trailing: {
            // Hidden instead of removed: building glass takes longer than a frame.
            Button("Clear") { module.clearSection() }
                .opacity(module.items.isEmpty ? 0 : 1)
                .allowsHitTesting(!module.items.isEmpty)
                .accessibilityHidden(module.items.isEmpty)
        }
    }

    @ViewBuilder private var content: some View {
        let items = module.items
        if items.isEmpty {
            // Without a glass tile, which would be rebuilt for every empty section.
            VStack(spacing: 2) {
                Text("Nothing Copied Yet").font(PanelStyle.title).foregroundStyle(.white)
                Text("Copied items stay here until you quit Mantle.").font(PanelStyle.detail).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
        } else {
            ScrollViewReader { proxy in
                Group {
                    if module.section == .text { rows(items) } else { tiles(items) }
                }
                .onChange(of: module.highlighted) { _, id in
                    guard let id else { return }
                    withAnimation(Motion.resolved(.smooth(duration: 0.2), reduceMotion: reduceMotion)) { proxy.scrollTo(id) }
                }
            }
            // A new section starts at its most recent item.
            .id(module.section)
        }
    }

    /// Scrolls under the bottom edge of the panel instead of stopping above it.
    private func rows(_ items: [ClipboardItem]) -> some View {
        ScrollView(.vertical) {
            LazyVStack(spacing: 0) {
                ForEach(items) { item in
                    ClipboardRow(item: item, isHighlighted: module.highlighted == item.id) { module.copy(item) }
                        .contextMenu { menu(for: item) }
                }
            }
        }
        .scrollIndicators(.never)
        .contentMargins(.bottom, NotchModel.bottomMargin, for: .scrollContent)
        .onScrollGeometryChange(for: Bool.self, of: { $0.contentOffset.y > 1 }) { isScrolled = $1 }
        .mask {
            VStack(spacing: 0) {
                LinearGradient(colors: [isScrolled ? .clear : .black, .black], startPoint: .top, endPoint: .bottom).frame(height: 12)
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: NotchModel.bottomMargin)
            }
        }
        .padding(.horizontal, -ClipboardRow.inset)
        .padding(.bottom, -NotchModel.bottomMargin)
    }

    private func tiles(_ items: [ClipboardItem]) -> some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 8) {
                ForEach(items) { item in
                    ClipboardTile(item: item, isHighlighted: module.highlighted == item.id) { module.copy(item) }
                        .contextMenu { menu(for: item) }
                }
            }
        }
        .scrollIndicators(.never)
        .scrollClipDisabled()
    }

    @ViewBuilder private func menu(for item: ClipboardItem) -> some View {
        Button("Copy") { module.copy(item) }
        Button("Delete", role: .destructive) { module.remove(item) }
        Divider()
        Button("Clear History", role: .destructive) { module.clear() }
    }

    /// The panel never takes focus, so VoiceOver needs to be told.
    private func announceHighlight() {
        guard let item = module.items.first(where: { $0.id == module.highlighted }) else { return }
        let name = switch item.content {
        case .text(let text): String(text.prefix(200))
        case .files(let urls): urls.map(\.lastPathComponent).formatted()
        case .image: String(localized: "Image")
        }
        AccessibilityNotification.Announcement(name).post()
    }
}

private struct SectionButton: View {
    let module: ClipboardModule
    let section: ClipboardItem.Section

    var body: some View {
        let isSelected = module.section == section
        Button { module.section = section } label: {
            Group {
                switch section {
                case .text: Text("Text")
                case .images: Text("Images")
                case .colors: Text("Colors")
                case .files: Text("Files")
                }
            }
            .foregroundStyle(.white)
        }
        // One button in both states, so switching never rebuilds its glass.
        .overlay { Capsule().fill(.white.opacity(isSelected ? 0.24 : 0)).allowsHitTesting(false) }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// One line of text, highlighted like a row in a system list.
private struct ClipboardRow: View {
    static let height: CGFloat = 28
    /// The highlight reaches past the text, which lines up with the header.
    static let inset: CGFloat = 8

    let item: ClipboardItem
    let isHighlighted: Bool
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(verbatim: line).frame(maxWidth: .infinity, alignment: .leading)
                if isHighlighted {
                    Image(systemName: "return").font(PanelStyle.caption).foregroundStyle(.secondary).accessibilityHidden(true)
                }
            }
            .font(PanelStyle.detail)
            .foregroundStyle(.white)
            .lineLimit(1)
            .padding(.horizontal, Self.inset)
            .frame(height: Self.height)
            .background(.white.opacity(isHighlighted ? 0.2 : isHovered ? 0.1 : 0), in: .rect(cornerRadius: 8, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityHint("Copies this item")
        .accessibilityAddTraits(isHighlighted ? .isSelected : [])
    }

    private var line: String {
        guard case .text(let text) = item.content else { return "" }
        return text.prefix(400).split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}

private struct ClipboardTile: View {
    let item: ClipboardItem
    let isHighlighted: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            content.overlay {
                if isHighlighted {
                    let shape = RoundedRectangle(cornerRadius: PanelStyle.tileRadius, style: .continuous)
                    // The dark line keeps the ring visible on light tiles.
                    shape.strokeBorder(.black.opacity(0.5), lineWidth: 4)
                    shape.strokeBorder(.white, lineWidth: 2.5)
                }
            }
        }
        .buttonStyle(PressButtonStyle())
        .accessibilityHint("Copies this item")
        .accessibilityAddTraits(isHighlighted ? .isSelected : [])
    }

    @ViewBuilder private var content: some View {
        switch item.content {
        case .text(let text):
            if let color = item.color { ColorTile(color: color, name: text.trimmingCharacters(in: .whitespacesAndNewlines)) }
        case .files(let urls):
            ThumbnailTile(.file(urls[0]), name: urls.count > 1 ? String(localized: "\(urls.count) files") : urls[0].lastPathComponent)
        case .image(let data):
            ThumbnailTile(.image(data), name: nil)
                .accessibilityLabel("Image")
        }
    }
}

private struct ColorTile: View {
    let color: ClipboardColor
    let name: String

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: PanelStyle.tileRadius, style: .continuous)
        shape
            .fill(color.color)
            .overlay { shape.strokeBorder(.white.opacity(0.14), lineWidth: 0.5) }
            .overlay(alignment: .bottom) {
                Text(verbatim: name)
                    .font(PanelStyle.caption)
                    .foregroundStyle(color.isLight ? .black : .white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.horizontal, 8)
                    .padding(.bottom, 7)
            }
            .frame(width: PanelStyle.tileSize, height: PanelStyle.tileSize)
            .contentShape(shape)
    }
}
