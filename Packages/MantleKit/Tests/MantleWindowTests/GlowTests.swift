import AppKit
import MantleCore
@testable import MantleWindow
@testable import MediaFeature
import SwiftUI
import Testing

/// Reads whether there is light in its body, as the app does.
private struct Lit: View {
    let model: NotchModel, registry: ModuleRegistry
    var body: some View {
        NotchSurface(model: model, isGlowing: registry.isGlowing) { EmptyView() } expanded: {
            Color.clear.frame(width: 360, height: 130)
        } tabBar: { EmptyView() } glow: { ModuleGlow(registry: registry) }
    }
}

@MainActor
struct GlowTests {
    private func cover() throws -> Data {
        let context = try #require(CGContext(
            data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(CGColor(srgbRed: 0.9, green: 0.1, blue: 0.1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
        let image = try #require(context.makeImage())
        return try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
    }

    /// How red the middle of the bottom edge of the notch is.
    private func redness(of view: NSView, height: CGFloat) throws -> Double {
        let image = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: image)
        let scale = CGFloat(image.pixelsHigh) / view.bounds.height
        let color = try #require(image.colorAt(x: image.pixelsWide / 2, y: Int((height - 8) * scale))?.usingColorSpace(.sRGB))
        return color.redComponent - color.blueComponent
    }

    @Test(arguments: [false, true])
    func lightsUpOnceTheCoverArrives(isOn: Bool) async throws {
        let settings = MantleSettings(defaults: UserDefaults(suiteName: "mantle.tests.\(UUID().uuidString)")!)
        settings.blursCover = isOn
        settings.progressiveBlur = false
        let media = MediaModule(helper: .init(script: URL(filePath: "/"), library: URL(filePath: "/")), settings: settings)
        let registry = ModuleRegistry(modules: [media], settings: settings)
        let model = NotchModel(geometry: NotchGeometry(
            screenFrame: CGRect(x: 0, y: 0, width: 1470, height: 956), safeAreaTop: 32,
            auxiliaryLeftWidth: 645, auxiliaryRightWidth: 646, menuBarHeight: 33
        ), settings: settings)
        model.adopt(media)
        model.open()
        let window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 560, height: 270), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopWindow)) - 1)
        let view = NSHostingView(rootView: Lit(model: model, registry: registry).frame(width: 560, height: 270, alignment: .top))
        view.sizingOptions = []
        window.contentView = view
        window.orderFrontRegardless()
        defer { window.close() }
        media.receive(MediaUpdate(players: [MediaMessage(title: "Song", artist: "Artist", isPlaying: true, duration: 200, elapsed: 10)]))
        try await Task.sleep(for: .milliseconds(600))
        let before = try redness(of: view, height: model.bodySize.height)
        #expect(before < 0.05)

        media.receive(MediaUpdate(players: [MediaMessage(title: "Song", artist: "Artist", isPlaying: true, duration: 200, elapsed: 11, artwork: try cover())]))
        var red = 0.0
        for _ in 0..<(!isOn ? 15 : 100) {
            try await Task.sleep(for: .milliseconds(100))
            red = try redness(of: view, height: model.bodySize.height)
            if red > 0.25 { break }
        }
        if !isOn { #expect(red < 0.05) } else { #expect(red > 0.25) }
    }

    private func picture() throws -> CGImage { try #require(NSBitmapImageRep(data: cover())?.cgImage) }

    @Test func standsStillInAPauseAndGoesOnFromThere() async throws {
        let window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 424, height: 172), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopWindow)) - 1)
        let view = GlowLayerView()
        window.contentView = view
        window.orderFrontRegardless()
        defer { window.close() }
        view.show(try picture())
        func place() throws -> CGFloat {
            CATransaction.flush()
            return try #require(view.scene?.sublayers?.first?.sublayers?.first?.presentation()).position.x
        }
        try await Task.sleep(for: .milliseconds(300))
        let start = try place()
        try await Task.sleep(for: .seconds(1))
        let moved = try place()
        #expect(abs(moved - start) > 1)

        view.setMoving(false)
        let paused = try place()
        try await Task.sleep(for: .seconds(1))
        let still = try place()
        #expect(abs(still - paused) < 0.5)

        // Another song still fades in, and the old one goes.
        view.show(try picture())
        for _ in 0..<50 where view.stage.sublayers?.count != 1 { try await Task.sleep(for: .milliseconds(100)) }
        #expect(view.stage.sublayers?.count == 1)
        #expect(view.scene?.presentation()?.opacity == 1)

        let before = try place()
        view.setMoving(true)
        let resumed = try place()
        #expect(abs(resumed - before) < 3)
        try await Task.sleep(for: .seconds(1))
        let after = try place()
        #expect(abs(after - resumed) > 1)
    }
}
