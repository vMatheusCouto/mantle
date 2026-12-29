import AppKit
import MantleCore
import MantleDesign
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
    public let contentHeight = PanelStyle.tileSize

    private(set) var items: [ShelfItem] = []
    /// Files being dragged out, wherever they are over.
    public internal(set) var draggedFiles: [URL] = []
    var selection = FileSelection()
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var scopedIDs: Set<UUID> = []
    /// Files that cannot be found now, for example on a disconnected drive.
    /// Kept so they return once the drive does.
    @ObservationIgnored private var missing: [Data] = []
    private static let bookmarksKey = "shelf.bookmarks"

    /// Files made here live here, until they leave the File Dock.
    @ObservationIgnored private let workshop: URL
    private var jobs = 0
    private let news = Announcement<ShelfNews>()

    public init(defaults: UserDefaults = .standard, workshop: URL = .applicationSupportDirectory.appending(path: "Mantle/File Dock")) {
        self.defaults = defaults
        self.workshop = workshop.standardizedFileURL
    }

    public var alertID: String? { news.value == nil ? nil : "\(news.count)" }
    @ViewBuilder public var alert: some View { if let news = news.value { ShelfAlert(news: news) } }

    @discardableResult
    public func perform(_ action: FileAction, on files: [URL]) -> Task<Void, Never>? {
        guard !files.isEmpty else { return nil }
        if action == .copyPath {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(files.map(\.path).joined(separator: "\n"), forType: .string)
            news.show(.copied(files.count == 1 ? files[0].lastPathComponent : nil, count: files.count), for: .seconds(2.5))
            return nil
        }
        jobs += 1
        return Task {
            defer { jobs -= 1 }
            do {
                let made = try await FileMaker.make(action, from: files, in: workshop, archiveName: String(localized: "Archive"))
                add(made)
                news.show(.made(made.count == 1 ? made[0].lastPathComponent : nil, count: made.count, action), for: .seconds(4))
            } catch {
                news.show(.failed(action), for: .seconds(4))
            }
        }
    }

    /// Deletes a file made here. Files from elsewhere are never touched.
    private func discard(_ item: ShelfItem) {
        let folder = item.url.deletingLastPathComponent().standardizedFileURL
        guard folder.deletingLastPathComponent().standardizedFileURL.path == workshop.path else { return }
        try? FileManager.default.removeItem(at: folder)
    }

    public var compactPriority: ActivityPriority? { jobs > 0 ? .elevated : items.isEmpty ? nil : .background }

    public var compactLeading: some View {
        Image(systemName: "tray.full.fill").accessibilityLabel("File Dock")
    }
    public var compactTrailing: some View {
        ZStack {
            if jobs > 0 {
                ProgressView().controlSize(.small)
            } else {
                Text(items.count, format: .number).monospacedDigit().contentTransition(.numericText())
            }
        }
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
        let old = items
        urls.filter(\.isFileURL).forEach(append)
        guard items.count != old.count else { return false }
        // The newest come first, where the File Dock opens.
        items = items.suffix(from: old.count) + old
        save()
        return true
    }

    var selectedItems: [ShelfItem] { items.filter { selection.ids.contains($0.id) } }

    func click(_ item: ShelfItem, extending: Bool = false) {
        selection.click(item.id, in: items.map(\.id), extending: extending)
    }

    func selectAll() { selection.selectAll(items.map(\.id)) }

    /// What an action on an item applies to: the whole selection if the item
    /// is part of it, otherwise only the item.
    func targets(of item: ShelfItem) -> [ShelfItem] {
        selection.ids.contains(item.id) ? selectedItems : [item]
    }

    func beginDrag(of item: ShelfItem) -> [URL] {
        draggedFiles = targets(of: item).map(\.url)
        return draggedFiles
    }

    func remove(_ removed: [ShelfItem]) {
        removed.forEach(endAccess)
        removed.forEach(discard)
        let ids = Set(removed.map(\.id))
        items.removeAll { ids.contains($0.id) }
        selection.remove(ids)
        save()
    }

    func removeAll() {
        items.forEach(endAccess)
        items.forEach(discard)
        items = []
        missing = []
        selection.clear()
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
