import AppKit
import MantleCore
import Observation
import SwiftUI

struct ShelfItem: Identifiable, Equatable {
    let id: UUID
    let url: URL
}

/// Holds files between a drag in and a drag out. Files stay where they are;
/// only bookmarks are stored.
@MainActor
@Observable
public final class ShelfModule: NotchModule {
    public let id = "shelf"
    public let title: LocalizedStringResource = "File Dock"
    public let symbolName = "tray"

    private(set) var items: [ShelfItem] = []
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var scopedIDs: Set<UUID> = []
    /// Files that cannot be found now, for example on a disconnected drive.
    /// Kept so they return once the drive does.
    @ObservationIgnored private var missing: [Data] = []
    private static let bookmarksKey = "shelf.bookmarks"

    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    public var compactPriority: ActivityPriority? { items.isEmpty ? nil : .background }

    public var compactLeading: some View {
        Image(systemName: "tray.full.fill").accessibilityLabel("File Dock")
    }
    public var compactTrailing: some View {
        Text(items.count, format: .number).monospacedDigit().contentTransition(.numericText())
    }
    public var expanded: some View { ShelfPanel(module: self) }

    public func start() {
        let bookmarks = defaults.array(forKey: Self.bookmarksKey) as? [Data] ?? []
        missing = []
        for bookmark in bookmarks {
            var isStale = false
            guard let url = try? URL(
                resolvingBookmarkData: bookmark,
                options: [.withSecurityScope, .withoutUI, .withoutMounting],
                bookmarkDataIsStale: &isStale
            ) else {
                missing.append(bookmark)
                continue
            }
            append(url)
        }
    }

    public func stop() {
        items.forEach(endAccess)
        items = []
    }

    @discardableResult
    public func add(_ urls: [URL]) -> Bool {
        let count = items.count
        urls.filter(\.isFileURL).forEach(append)
        guard items.count != count else { return false }
        save()
        return true
    }

    func remove(_ item: ShelfItem) {
        endAccess(item)
        items.removeAll { $0.id == item.id }
        save()
    }

    func removeAll() {
        items.forEach(endAccess)
        items = []
        missing = []
        save()
    }

    private func append(_ url: URL) {
        let url = url.standardizedFileURL
        guard !items.contains(where: { $0.url == url }) else { return }
        let item = ShelfItem(id: UUID(), url: url)
        if url.startAccessingSecurityScopedResource() { scopedIDs.insert(item.id) }
        items.append(item)
    }

    private func endAccess(_ item: ShelfItem) {
        if scopedIDs.remove(item.id) != nil { item.url.stopAccessingSecurityScopedResource() }
    }

    private func save() {
        let bookmarks = items.compactMap { try? $0.url.bookmarkData(options: .withSecurityScope) }
        defaults.set(bookmarks + missing, forKey: Self.bookmarksKey)
    }
}
