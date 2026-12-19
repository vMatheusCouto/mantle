import Foundation
import Testing
@testable import ShelfFeature

@MainActor
struct ShelfModuleTests {
    @Test func addsFilesOnceAndIgnoresWebLinks() throws {
        let defaults = try #require(UserDefaults(suiteName: "mantle.tests.\(UUID().uuidString)"))
        let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).txt")
        try Data("x".utf8).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }

        let module = ShelfModule(defaults: defaults)
        #expect(module.compactPriority == nil)
        #expect(module.add([file, file]))
        #expect(!module.add([file, URL(string: "https://example.com")!]))
        #expect(module.items.count == 1)
        #expect(module.compactPriority == .background)
        module.removeAll()
        #expect(module.compactPriority == nil)
    }

    @Test func keepsFilesThatCannotBeFoundRightNow() throws {
        let defaults = try #require(UserDefaults(suiteName: "mantle.tests.\(UUID().uuidString)"))
        let unreachable = Data("unreachable".utf8)
        defaults.set([unreachable], forKey: "shelf.bookmarks")
        let shelf = ShelfModule(defaults: defaults)
        shelf.start()
        #expect(shelf.items.isEmpty)

        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try Data().write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        #expect(shelf.add([file]))
        #expect((defaults.array(forKey: "shelf.bookmarks") as? [Data])?.contains(unreachable) == true)

        shelf.removeAll()
        #expect(defaults.array(forKey: "shelf.bookmarks")?.isEmpty == true)
    }
}

struct FileSelectionTests {
    private let ids = (0..<5).map { _ in UUID() }

    @Test func clicksAddAndRemoveWithoutHoldingKeys() {
        var selection = FileSelection()
        selection.click(ids[1], in: ids)
        selection.click(ids[3], in: ids)
        #expect(selection.ids == [ids[1], ids[3]])
        selection.click(ids[1], in: ids)
        #expect(selection.ids == [ids[3]])
        selection.click(ids[4], in: ids)
        selection.click(ids[2], in: ids, extending: true)
        #expect(selection.ids == Set(ids[2...4]))
    }

    @MainActor @Test func actionsApplyToTheWholeSelection() throws {
        let defaults = try #require(UserDefaults(suiteName: "mantle.tests.\(UUID().uuidString)"))
        let module = ShelfModule(defaults: defaults)
        module.add(["a", "b", "c"].map { URL(filePath: "/tmp/mantle-\($0).txt") })
        let items = module.items
        module.click(items[0])
        module.click(items[1])
        #expect(module.targets(of: items[0]) == [items[0], items[1]])
        #expect(module.targets(of: items[2]) == [items[2]])
        module.remove(module.targets(of: items[1]))
        #expect(module.items == [items[2]])
        #expect(module.selection.ids.isEmpty)
    }
}
