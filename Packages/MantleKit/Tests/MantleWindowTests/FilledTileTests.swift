import AppKit
import MantleCore
import SwiftUI
import Testing
@testable import ClipboardFeature
@testable import MantleDesign
@testable import MantleWindow
@testable import ShelfFeature

@MainActor
struct FilledTileTests {
    private func picture(_ size: NSSize, _ first: NSColor, _ second: NSColor) throws -> Data {
        let image = NSImage(size: size, flipped: false) { rect in
            NSGradient(starting: first, ending: second)?.draw(in: rect, angle: 60)
            NSColor.white.setFill()
            for x in stride(from: CGFloat(0), to: rect.width, by: 40) { NSRect(x: x, y: 0, width: 8, height: rect.height).fill() }
            return true
        }
        let bitmap = try #require(image.tiffRepresentation.flatMap(NSBitmapImageRep.init(data:)))
        return try #require(bitmap.representation(using: .png, properties: [:]))
    }

    /// Stripes stay sharp at the top and disappear at the bottom.
    @Test func blursTowardTheBottom() async throws {
        let thumbnail = try #require(await Thumbnail.load(.image(picture(NSSize(width: 800, height: 400), .systemTeal, .systemIndigo)), scale: 2))
        let bitmap = NSBitmapImageRep(cgImage: thumbnail.image)
        #expect(bitmap.pixelsWide == 192 && bitmap.pixelsHigh == 192)
        func contrast(row: Int) -> CGFloat {
            let values = (20..<172).compactMap { bitmap.colorAt(x: $0, y: row)?.redComponent }
            return (values.max() ?? 0) - (values.min() ?? 0)
        }
        #expect(contrast(row: 20) > 0.5)
        #expect(contrast(row: 185) < contrast(row: 20) / 2)
    }

    @Test func picturesFillTheirTiles() async throws {
        let defaults = try #require(UserDefaults(suiteName: "mantle.tests.\(UUID().uuidString)"))
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let files = ["Beach at sunset.png", "Poster.png", "Archive.zip"].map { folder.appending(path: $0) }
        try picture(NSSize(width: 900, height: 500), .systemOrange, .systemPink).write(to: files[0])
        try picture(NSSize(width: 400, height: 700), .systemGreen, .systemBlue).write(to: files[1])
        try Data("zip".utf8).write(to: files[2])

        let shelf = ShelfModule(defaults: defaults)
        shelf.add(files)
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        let clipboard = ClipboardModule(pasteboard: pasteboard)
        pasteboard.clearContents()
        pasteboard.writeObjects([files[1] as NSURL])
        clipboard.captureIfChanged()
        pasteboard.clearContents()
        pasteboard.setData(try picture(NSSize(width: 1280, height: 720), .systemTeal, .systemIndigo), forType: .png)
        clipboard.captureIfChanged()

        let settings = MantleSettings(defaults: defaults)
        let registry = ModuleRegistry(modules: [shelf, clipboard], settings: settings)
        let model = NotchModel(
            geometry: NotchGeometry(
                screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 982),
                safeAreaTop: 38,
                auxiliaryLeftWidth: 662,
                auxiliaryRightWidth: 662,
                menuBarHeight: 38
            ),
            settings: settings
        )
        model.open()
        let panel = NotchPanel(contentRect: NSRect(origin: .zero, size: NotchScreenCoordinator.canvasSize))
        panel.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopWindow)) - 1)
        let host = NSHostingView(rootView: NotchSurface(model: model) { EmptyView() } expanded: {
            ExpandedPanelView(registry: registry)
        } tabBar: {
            ModuleTabBar(registry: registry)
        }.background(.gray))
        panel.contentView = host
        panel.orderFrontRegardless()
        defer { panel.close() }

        for module in registry.modules {
            registry.select(module.id)
            model.adopt(module)
            try await Task.sleep(for: .milliseconds(900))
            if module.id == shelf.id {
                shelf.selectAll()
                shelf.click(shelf.items[2])
                try await Task.sleep(for: .milliseconds(200))
            }
            #expect(model.hoverSize.height <= NotchScreenCoordinator.canvasSize.height)
            try capture(panel, named: "filled-\(module.id)")
            try await expectSpokenNames(in: host, panel: module.id)
            if module.id == clipboard.id {
                for color in ["#34C759", "rgb(255, 149, 0)", "#F5F5F7"] {
                    pasteboard.clearContents()
                    pasteboard.setString(color, forType: .string)
                    clipboard.captureIfChanged()
                }
                clipboard.setKeyboardActive(true)
                try await Task.sleep(for: .milliseconds(400))
                try capture(panel, named: "filled-colors")
                clipboard.section = .text
                try await Task.sleep(for: .milliseconds(400))
                try capture(panel, named: "filled-empty")
            }
        }
    }
}
