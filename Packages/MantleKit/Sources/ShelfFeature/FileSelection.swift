import Foundation

/// Selects the way Photos does: a click adds or removes one, without holding
/// a key, and Shift extends from the last one clicked.
struct FileSelection: Equatable {
    private(set) var ids: Set<UUID> = []
    private var anchor: UUID?

    mutating func click(_ id: UUID, in order: [UUID], extending: Bool = false) {
        if extending, let anchor, let start = order.firstIndex(of: anchor), let end = order.firstIndex(of: id) {
            ids.formUnion(order[min(start, end)...max(start, end)])
        } else if ids.remove(id) == nil {
            ids.insert(id)
        }
        anchor = id
    }

    mutating func selectAll(_ order: [UUID]) { ids = Set(order) }
    mutating func clear() { self = FileSelection() }
    mutating func remove(_ removed: Set<UUID>) { ids.subtract(removed) }
}
