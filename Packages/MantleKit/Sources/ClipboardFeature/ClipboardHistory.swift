import Foundation
import UniformTypeIdentifiers

struct ClipboardItem: Identifiable, Sendable, Equatable {
    enum Content: Sendable, Equatable {
        case text(String)
        case files([URL])
        case image(Data)
    }

    /// In the order they are shown.
    enum Section: Int, Sendable { case text, images, colors, files }

    let id: UUID
    let content: Content
    let section: Section
    /// Set when the text is nothing but a color, such as `#FF9500`.
    let color: ClipboardColor?

    var byteCount: Int {
        switch content {
        case .text(let text): text.utf8.count
        case .files: 0
        case .image(let data): data.count
        }
    }

    init(id: UUID = UUID(), content: Content) {
        self.id = id
        self.content = content
        color = if case .text(let text) = content { ClipboardColor(text) } else { nil }
        section = switch content {
        case .text: color == nil ? .text : .colors
        case .image: .images
        case .files(let urls): urls.allSatisfy(Self.isImage) ? .images : .files
        }
    }

    private static func isImage(_ url: URL) -> Bool {
        UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) ?? false
    }
}

/// Most recent first, without duplicates, bounded in size.
struct ClipboardHistory: Sendable, Equatable {
    private(set) var items: [ClipboardItem] = []
    let limit: Int
    /// Bounds memory, since a few large images outweigh everything else.
    let maximumBytes: Int

    init(limit: Int = 50, maximumBytes: Int = 64_000_000) {
        self.limit = limit
        self.maximumBytes = maximumBytes
    }

    /// Returns whether the content was not already the most recent.
    @discardableResult
    mutating func insert(_ content: ClipboardItem.Content) -> Bool {
        if items.first?.content == content { return false }
        items.removeAll { $0.content == content }
        items.insert(ClipboardItem(content: content), at: 0)
        if items.count > limit { items.removeLast(items.count - limit) }
        var bytes = items.reduce(0) { $0 + $1.byteCount }
        while bytes > maximumBytes, items.count > 1 { bytes -= items.removeLast().byteCount }
        return true
    }

    mutating func remove(_ id: ClipboardItem.ID) { items.removeAll { $0.id == id } }
    mutating func removeAll(in section: ClipboardItem.Section) { items.removeAll { $0.section == section } }
    mutating func removeAll() { items.removeAll() }
}
