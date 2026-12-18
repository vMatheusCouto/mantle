import Foundation

/// Selects the way Finder does: a click picks one, Command adds or removes
/// one, and Shift extends from the last one clicked.
struct FileSelection: Equatable {
    private(set) var ids: Set<UUID> = []
    private var anchor: UUID?

    mutating func click(_ id: UUID, in order: [UUID], command: Bool = false, shift: Bool = false) {
        if shift, let anchor, let start = order.firstIndex(of: anchor), let end = order.firstIndex(of: id) {
            let range = Set(order[min(start, end)...max(start, end)])
            ids = command ? ids.union(range) : range
            return
        }
        if command {
            if ids.remove(id) == nil { ids.insert(id) }
        } else {
            ids = [id]
        }
        anchor = id
    }

    mutating func selectAll(_ order: [UUID]) { ids = Set(order) }
    mutating func clear() { self = FileSelection() }
    mutating func remove(_ removed: Set<UUID>) { ids.subtract(removed) }
}
