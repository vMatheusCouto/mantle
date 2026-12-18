import Foundation

struct ClipboardItem: Identifiable, Sendable, Equatable {
    enum Content: Sendable, Equatable {
        case text(String)
        case files([URL])
        case image(Data)
    }

    let id: UUID
    let content: Content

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

    mutating func insert(_ content: ClipboardItem.Content) {
        if items.first?.content == content { return }
        items.removeAll { $0.content == content }
        items.insert(ClipboardItem(content: content), at: 0)
        if items.count > limit { items.removeLast(items.count - limit) }
        var bytes = items.reduce(0) { $0 + $1.byteCount }
        while bytes > maximumBytes, items.count > 1 { bytes -= items.removeLast().byteCount }
    }

    mutating func remove(_ id: ClipboardItem.ID) { items.removeAll { $0.id == id } }
    mutating func removeAll() { items.removeAll() }
}
