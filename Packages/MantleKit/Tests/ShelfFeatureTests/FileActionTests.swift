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
        #expect(FileAction.available(for: [url("A.app")]) == [.install, .compress])
        #expect(FileAction.available(for: [url("A.dmg")]) == [.install, .compress])
        #expect(FileAction.available(for: [url("A.app"), url("B.app")]) == [.compress])
        #expect(FileAction.available(for: [URL(filePath: "/Applications/A.app")]) == [.compress])
    }

    private func app(_ version: String, in folder: URL) throws -> URL {
        let app = folder.appending(path: "Mantle Test Dummy.app"), contents = app.appending(path: "Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        try Data(version.utf8).write(to: contents.appending(path: "version"))
        return app
    }

    @Test func asksBeforeReplacingAnApp() async throws {
        let folder = try folder(), other = try self.folder()
        defer { for url in [folder, other] { try? FileManager.default.removeItem(at: url) } }
        let new = try app("2", in: folder), old = try app("1", in: other)
        let shelf = try shelf(in: folder)
        await shelf.install(new, in: other).value
        #expect(shelf.news.value == .notInstalled(new, name: "Mantle Test Dummy", .exists, hadOld: false))
        #expect(try String(contentsOf: old.appending(path: "Contents/version"), encoding: .utf8) == "1")
    }

    /// Needs permission to control Finder, and leaves fake apps in the Trash.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["MANTLE_FINDER"] != nil))
    func installsWithFinder() async throws {
        let folder = try folder(), other = try self.folder()
        defer { for url in [folder, other] { try? FileManager.default.removeItem(at: url) } }
        let shelf = try shelf(in: folder), target = other.appending(path: "Mantle Test Dummy.app")
        func installed() -> String? { try? String(contentsOf: target.appending(path: "Contents/version"), encoding: .utf8) }
        let first = try app("1", in: folder)
        await shelf.install(first, in: other).value
        #expect(installed() == "1")
        try Data("2".utf8).write(to: first.appending(path: "Contents/version"))
        await shelf.install(first, in: other).value
        #expect(installed() == "1")
        await shelf.install(first, replaces: true, in: other).value
        #expect(installed() == "2")
        guard case .installed(let made)? = shelf.news.value else { return #expect(Bool(false), "\(String(describing: shelf.news.value))") }
        #expect(made.lastPathComponent == "Mantle Test Dummy.app")
        await shelf.install(folder.appending(path: "Missing.app"), in: other).value
        guard case .notInstalled(_, _, .finder, _)? = shelf.news.value else { return #expect(Bool(false), "\(String(describing: shelf.news.value))") }
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["MANTLE_FINDER"] != nil), arguments: [1, 0])
    func installsFromADisk(apps: Int) async throws {
        let folder = try folder(), other = try self.folder(), content = folder.appending(path: "disk")
        defer { for url in [folder, other] { try? FileManager.default.removeItem(at: url) } }
        try FileManager.default.createDirectory(at: content, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: content.appending(path: "Read Me.txt"))
        if apps > 0 { _ = try app("1", in: content) }
        try FileManager.default.createSymbolicLink(at: content.appending(path: "Applications"), withDestinationURL: other)
        let image = folder.appending(path: "Dummy.dmg")
        let make = try Process.run(URL(filePath: "/usr/bin/hdiutil"), arguments: ["create", "-quiet", "-volname", "Mantle Test \(apps)", "-srcfolder", content.path, image.path])
        make.waitUntilExit()
        let shelf = try shelf(in: folder), version = other.appending(path: "Mantle Test Dummy.app/Contents/version")
        await shelf.install(image, in: other).value
        guard apps > 0 else {
            #expect(shelf.news.value == .notInstalled(image, name: "Dummy", .noApp, hadOld: false))
            await AppInstaller.eject(try #require(await AppInstaller.volume(of: image)), of: image)
            return
        }
        #expect(FileManager.default.fileExists(atPath: version.path), "\(String(describing: shelf.news.value))")
        #expect(await AppInstaller.volume(of: image) == nil, "Ejected")
        await shelf.install(image, in: other).value
        #expect(shelf.news.value == .notInstalled(image, name: "Mantle Test Dummy", .exists, hadOld: false))
        #expect(await AppInstaller.volume(of: image) != nil, "Waits for the answer")
        await shelf.install(image, replaces: true, in: other).value
        guard case .installed? = shelf.news.value else { return #expect(Bool(false), "\(String(describing: shelf.news.value))") }
        #expect(await AppInstaller.volume(of: image) == nil, "Ejected")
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
