import AppKit
import MantleCore
import MantleDesign
import SwiftUI
import Testing
import UniformTypeIdentifiers
@testable import MantleWindow
@testable import ShelfFeature

@MainActor
struct FileDropTests {
    private func stage(adding modules: [any NotchModule] = []) throws -> NotchStage {
        let wallpaper = Image(nsImage: NSImage(contentsOfFile: "/System/Library/CoreServices/DefaultDesktop.heic") ?? NSImage())
            .resizable().scaledToFill().frame(width: 480, height: 270).clipped()
        return try NotchStage(background: wallpaper, adding: modules)
    }

    private func move(_ model: NotchModel, _ y: CGFloat, x: CGFloat = -40) {
        model.drop.moved(to: CGPoint(x: x, y: y), closed: model.geometry.notchRect.size, notchHeight: model.geometry.notchRect.height, isReadable: true)
        model.setHasFiles(model.drop.isActive)
    }

    private func destinations() throws -> [FileDropModel.Destination] {
        try ["com.apple.share.AirDrop.send", "net.blip.macos.share"].enumerated().map { index, name in
            let image = NSSharingService(named: .init(name))?.image ?? NSWorkspace.shared.icon(for: .application)
            var rect = CGRect(x: 0, y: 0, width: 40, height: 40)
            return .init(id: name, title: ["AirDrop", "Blip"][index], icon: try #require(image.cgImage(forProposedRect: &rect, context: nil, hints: nil)))
        }
    }

    private func picture(in folder: URL) throws -> URL {
        let image = NSImage(size: NSSize(width: 900, height: 600), flipped: false) { rect in
            NSGradient(colors: [.systemGreen, .systemPink, .systemIndigo])?.draw(in: rect, angle: 50)
            NSColor.white.withAlphaComponent(0.5).setStroke()
            for radius in stride(from: CGFloat(60), to: 700, by: 60) {
                NSBezierPath(ovalIn: NSRect(x: 200 - radius, y: 100 - radius, width: radius * 2, height: radius * 2)).stroke()
            }
            return true
        }
        let url = folder.appending(path: "Holiday.png")
        let bitmap = try #require(image.tiffRepresentation.flatMap(NSBitmapImageRep.init(data:)))
        try #require(bitmap.representation(using: .png, properties: [:])).write(to: url)
        return url
    }

    @Test func showsTheFileAcrossTheNotch() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let archive = folder.appending(path: "Archive.zip")
        try Data("zip".utf8).write(to: archive)
        let photo = try picture(in: folder)
        for (name, files) in [("picture", [photo]), ("archive", [archive]), ("several", [photo, archive, photo])] {
            let stage = try stage()
            defer { stage.panel.close() }
            let model = stage.model
            model.drop.destinations = try destinations()
            let preview = await FilePreview.load(files, title: files.count > 1 ? "3 files" : files[0].lastPathComponent, size: CGSize(width: 340, height: 178), scale: 2)
            #expect(preview.image != nil && (preview.icon != nil) == (name == "archive"))
            move(model, 20)
            model.drop.preview = preview
            #expect(model.presentation == .files)
            try await Task.sleep(for: .milliseconds(800))
            try capture(stage.panel, named: "files-\(name)-keep")
            move(model, 200)
            try await Task.sleep(for: .milliseconds(700))
            #expect(model.drop.target.sends)
            try capture(stage.panel, named: "files-\(name)-send")
            _ = model.drop.dropped()
            model.setHasFiles(false)
            #expect(model.presentation == .compact)
        }
    }

    private func dock(with files: [URL]) throws -> ShelfModule {
        let shelf = ShelfModule(defaults: try #require(UserDefaults(suiteName: "mantle.tests.\(UUID().uuidString)")))
        shelf.add(files)
        return shelf
    }

    @Test func tabsOfferToSendFilesFromTheDock() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let shelf = try dock(with: [picture(in: folder)])
        let stage = try stage(adding: [shelf])
        defer { stage.panel.close() }
        let model = stage.model
        stage.registry.select(shelf.id)
        model.adopt(shelf)
        model.open()
        try await Task.sleep(for: .milliseconds(900))
        try capture(stage.panel, named: "dock-tabs")
        let size = model.bodySize
        model.drop.destinations = try destinations()
        model.drop.beginFromDock()
        try await Task.sleep(for: .milliseconds(700))
        try capture(stage.panel, named: "dock-drag")
        model.drop.movedFromDock(to: CGPoint(x: 50, y: size.height + 25), panelHeight: size.height)
        try await Task.sleep(for: .milliseconds(400))
        #expect(model.drop.target == .send(1) && model.bodySize == size)
        try capture(stage.panel, named: "dock-send")
        model.drop.end()
        try await Task.sleep(for: .milliseconds(700))
        try capture(stage.panel, named: "dock-after")
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["MANTLE_PERFORMANCE"] != nil))
    func tabsChangeWithoutDroppingFrames() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let shelf = try dock(with: [picture(in: folder)])
        let stage = try stage(adding: [shelf])
        defer { stage.panel.close() }
        let model = stage.model
        stage.registry.select(shelf.id)
        model.adopt(shelf)
        model.open()
        try await Task.sleep(for: .seconds(1.5))
        for round in 1...3 {
            let recorder = try #require(FrameRecorder(screen: .main))
            model.drop.destinations = try destinations()
            recorder.begin("pick up")
            model.drop.beginFromDock()
            try await Task.sleep(for: .milliseconds(600))
            for x in [-50, 50, -50] as [CGFloat] {
                recorder.begin("aim \(Int(x))")
                model.drop.movedFromDock(to: CGPoint(x: x, y: model.bodySize.height + 25), panelHeight: model.bodySize.height)
                try await Task.sleep(for: .milliseconds(300))
            }
            recorder.begin("let go")
            model.drop.end()
            try await Task.sleep(for: .milliseconds(600))
            let result = recorder.stop()
            print("PERF dock \(round): \(result.frames) frames, dropped \(result.dropped) \(recorder.drops)")
            #expect(result.dropped == 0)
        }
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["MANTLE_PERFORMANCE"] != nil))
    func followsFilesWithoutDroppingFrames() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = try picture(in: folder)
        let stage = try stage()
        defer { stage.panel.close() }
        let model = stage.model
        try await Task.sleep(for: .seconds(1))
        for round in 1...3 {
            let clock = ContinuousClock.now
            model.drop.destinations = try destinations()
            print("PERF lookup \(ContinuousClock.now - clock)")
            let recorder = try #require(FrameRecorder(screen: .main))
            recorder.begin("near")
            move(model, 150)
            Task { await FilePreview.warmUp() }
            try await Task.sleep(for: .milliseconds(250))
            recorder.begin("open")
            move(model, 10)
            let opened = ContinuousClock.now
            let load = Task {
                let preview = await FilePreview.load([url, url, url], title: "3 files", size: CGSize(width: 340, height: 178), scale: 2)
                print("PERF loaded after \(ContinuousClock.now - opened)")
                if ProcessInfo.processInfo.environment["LOADONLY"] == nil { model.drop.preview = preview }
            }
            for (index, y) in ([20, 60, 120, 200, 200, 100, 200] as [CGFloat]).enumerated() {
                if index > 0 { recorder.begin("\(index): y \(Int(y))") }
                move(model, y, x: y == 200 ? 40 : -40)
                try await Task.sleep(for: .milliseconds(450))
            }
            recorder.begin("close")
            _ = model.drop.dropped()
            model.setHasFiles(false)
            try await Task.sleep(for: .milliseconds(700))
            await load.value
            let result = recorder.stop()
            print("PERF files \(round): \(result.frames) frames, dropped \(result.dropped), longest \((result.longest * 1000).formatted(.number.precision(.fractionLength(1)))) ms \(recorder.drops)")
            #expect(result.dropped == 0)
        }
    }
}
