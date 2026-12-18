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
