import Foundation

struct ClipboardItem: Identifiable, Sendable, Equatable {
    enum Content: Sendable, Equatable {
        case text(String)
        case files([URL])
        case image(Data)
    }

    let id: UUID
    let content: Content

    init(id: UUID = UUID(), content: Content) {
        self.id = id
        self.content = content
    }
}

/// Most recent first, without duplicates, bounded in size.
struct ClipboardHistory: Sendable, Equatable {
    private(set) var items: [ClipboardItem] = []
    let limit: Int

    init(limit: Int = 50) { self.limit = limit }

    mutating func insert(_ content: ClipboardItem.Content) {
        if items.first?.content == content { return }
        items.removeAll { $0.content == content }
        items.insert(ClipboardItem(content: content), at: 0)
        if items.count > limit { items.removeLast(items.count - limit) }
    }

    mutating func remove(_ id: ClipboardItem.ID) { items.removeAll { $0.id == id } }
    mutating func removeAll() { items.removeAll() }
}
