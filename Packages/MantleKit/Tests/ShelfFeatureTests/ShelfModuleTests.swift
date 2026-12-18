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
}
