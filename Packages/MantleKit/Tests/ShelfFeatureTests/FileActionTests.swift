import AppKit
import ImageIO
import Testing
@testable import ShelfFeature

@MainActor
struct FileActionTests {
    private func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func shelf(in folder: URL) throws -> ShelfModule {
        ShelfModule(defaults: try #require(UserDefaults(suiteName: "mantle.tests.\(UUID().uuidString)")), workshop: folder.appending(path: "made"))
    }

    @Test func offersOnlyWhatFits() {
        func url(_ name: String) -> URL { URL(filePath: "/tmp/\(name)") }
        #expect(FileAction.available(for: []) == [.compress])
        #expect(FileAction.available(for: [url("a.pdf")]) == [.compress])
        #expect(FileAction.available(for: [url("a.heic"), url("b.png")]).last == .toJPEG)
        #expect(FileAction.available(for: [url("a.jpg")]).last == .toPNG)
        #expect(FileAction.available(for: [url("a.jpg"), url("b.txt")]) == [.compress])
    }

    @Test func compressesAndDeletesOnlyWhatItMade() async throws {
        let folder = try folder(), other = try self.folder()
        defer { for url in [folder, other] { try? FileManager.default.removeItem(at: url) } }
        let files = [folder.appending(path: "Notes é.txt"), other.appending(path: "Notes é.txt")]
        for (index, file) in files.enumerated() { try Data("file \(index)".utf8).write(to: file) }
        let shelf = try shelf(in: folder)
        shelf.add([files[0]])
        await shelf.perform(.compress, on: files)?.value
        #expect(shelf.items.count == 2 && shelf.alertID != nil && shelf.compactPriority == .background)
        let archive = try #require(shelf.items.first?.url)
        let out = folder.appending(path: "out")
        let unzip = try Process.run(URL(filePath: "/usr/bin/ditto"), arguments: ["-x", "-k", archive.path, out.path])
        unzip.waitUntilExit()
        let names = try FileManager.default.contentsOfDirectory(atPath: out.path).map(\.precomposedStringWithCanonicalMapping).sorted()
        #expect(names == ["Notes é 2.txt", "Notes é.txt"])
        shelf.removeAll()
        #expect(!FileManager.default.fileExists(atPath: archive.path))
        #expect(files.allSatisfy { FileManager.default.fileExists(atPath: $0.path) })
    }

    @Test func convertsPictures() async throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "Clear.png")
        let context = try #require(CGContext(
            data: nil, width: 20, height: 10, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        let picture = try #require(context.makeImage())
        try #require(NSBitmapImageRep(cgImage: picture).representation(using: .png, properties: [:])).write(to: file)
        let shelf = try shelf(in: folder)
        await shelf.perform(.toJPEG, on: [file])?.value
        let made = try #require(shelf.items.first?.url)
        #expect(made.lastPathComponent == "Clear.jpg")
        let result = try #require(NSBitmapImageRep(data: Data(contentsOf: made)))
        #expect(result.pixelsWide == 20 && result.pixelsHigh == 10)
        // What was clear turns white, not black.
        #expect(try #require(result.colorAt(x: 5, y: 5)?.usingColorSpace(.sRGB)).redComponent > 0.95)
    }

    @Test func saysWhenAPictureIsBroken() async throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "Broken.png")
        try Data("no picture".utf8).write(to: file)
        let shelf = try shelf(in: folder)
        await shelf.perform(.toJPEG, on: [file])?.value
        #expect(shelf.items.isEmpty && shelf.alertID != nil)
    }
}
