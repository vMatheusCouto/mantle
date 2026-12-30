import AppKit
import MantleCore
import SwiftUI
import Testing
@testable import MantleWindow
@testable import MediaFeature
@testable import ShelfFeature
@testable import TimerFeature

/// Swipes, typed times and what can be done with a file.
@MainActor
@Suite(.serialized)
struct NotchInputTests {
    private func stage(adding modules: [any NotchModule] = []) throws -> NotchStage {
        let wallpaper = Image(nsImage: NSImage(contentsOfFile: "/System/Library/CoreServices/DefaultDesktop.heic") ?? NSImage())
            .resizable().scaledToFill().frame(width: 560, height: 270).clipped()
        return try NotchStage(background: wallpaper, adding: modules)
    }

    private func scroll(_ x: Double, _ y: Double, phase: Int64, on view: NSView) throws {
        let event = try #require(CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: Int32(y), wheel2: Int32(x), wheel3: 0))
        event.setIntegerValueField(.scrollWheelEventScrollPhase, value: phase)
        event.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
        view.scrollWheel(with: try #require(NSEvent(cgEvent: event)))
    }

    @Test func theTrackpadReachesTheNotch() throws {
        let settings = MantleSettings(defaults: try #require(UserDefaults(suiteName: "mantle.tests.\(UUID().uuidString)")))
        let model = NotchModel(geometry: NotchGeometry(
            screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 982), safeAreaTop: 38,
            auxiliaryLeftWidth: 662, auxiliaryRightWidth: 662, menuBarHeight: 38
        ), settings: settings)
        var skips = 0
        model.onSidewaysSwipe = { _ in skips += 1; return true }
        let view = NotchHostingView(model: model, rootView: Color.clear)
        try scroll(0, 0, phase: 1, on: view)
        for _ in 0..<12 { try scroll(-9, 0, phase: 2, on: view) }
        try scroll(0, 0, phase: 4, on: view)
        #expect(skips == 1 && model.presentation == .idle)
        // A mouse wheel has no phases.
        for _ in 0..<12 { try scroll(-9, 0, phase: 0, on: view) }
        #expect(skips == 1)
        settings.answersSwipes = false
        try scroll(0, 0, phase: 1, on: view)
        for _ in 0..<12 { try scroll(-9, 0, phase: 2, on: view) }
        #expect(skips == 1)
    }

    @Test func aSwipeSkipsTheSong() async throws {
        let stage = try stage()
        defer { stage.panel.close() }
        let media = try #require(stage.registry.modules.first as? MediaModule)
        var sent: [MediaCommand] = []
        media.deliver = { command, _ in sent.append(command) }
        try await Task.sleep(for: .milliseconds(500))
        #expect(media.swipe(forward: true))
        try await Task.sleep(for: .milliseconds(450))
        try capture(stage.panel, named: "skip")
        #expect(media.swipe(forward: false))
        #expect(sent == [.next, .previous])
    }

    @Test func aNearMissPicksTheNearestTab() async throws {
        let stage = try stage()
        defer { stage.panel.close() }
        stage.registry.select("media")
        stage.model.open()
        try await Task.sleep(for: .milliseconds(900))
        let size = stage.panel.frame.size, bar = stage.model.bodySize.height + NotchModel.tabBarSpacing
        func click(_ x: CGFloat, _ y: CGFloat) async throws {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = try #require(NSEvent.mouseEvent(
                    with: type, location: NSPoint(x: x, y: size.height - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: stage.panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
                ))
                stage.panel.sendEvent(event)
                try await Task.sleep(for: .milliseconds(60))
            }
            try await Task.sleep(for: .milliseconds(150))
        }
        /// A busy Mac may still be opening the notch, so it gets more than one chance.
        func pick(_ id: String, at x: CGFloat, _ y: CGFloat) async throws {
            for _ in 0..<20 where stage.registry.selectedModule?.id != id { try await click(x, y) }
            #expect(stage.registry.selectedModule?.id == id)
        }
        // Beside the last tab, then above the first one.
        try await pick("timer", at: size.width / 2 + 46 + 5, bar + 20)
        try await pick("media", at: size.width / 2 - 25, bar - 5)
    }

    @Test func theOpenPanelTurnsToTheNextSong() async throws {
        let stage = try stage()
        defer { stage.panel.close() }
        let media = try #require(stage.registry.modules.first as? MediaModule)
        var sent: [MediaCommand] = []
        media.deliver = { command, _ in sent.append(command) }
        stage.model.open()
        try await Task.sleep(for: .milliseconds(800))
        // Let go early: it springs back.
        #expect(!media.drag(to: -40))
        try await Task.sleep(for: .milliseconds(250))
        try capture(stage.panel, named: "turn-1pushed")
        #expect(!media.endDrag(velocity: 0) && sent.isEmpty)
        try await Task.sleep(for: .milliseconds(600))
        #expect(media.turn.offset == 0 && media.turn.opacity == 1)
        // Past the point, and changed one's mind.
        #expect(media.drag(to: -90) && !media.drag(to: -20))
        #expect(!media.endDrag(velocity: 300) && sent.isEmpty)
        // A short flick is enough.
        _ = media.drag(to: 30)
        #expect(media.endDrag(velocity: 900) && sent == [.previous])
        #expect(media.turn.opacity == 0)
        // With Reduce Motion it only fades.
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { #expect(media.turn.offset > 0 && media.turn.blur > 10) }
        try await Task.sleep(for: .milliseconds(90))
        try capture(stage.panel, named: "turn-3leaving")
        for _ in 0..<200 where media.turn.offset != 0 { try await Task.sleep(for: .milliseconds(50)) }
        try await Task.sleep(for: .milliseconds(600))
        #expect(media.turn.offset == 0 && media.turn.opacity == 1 && media.turn.blur == 0)
        try capture(stage.panel, named: "turn-2settled")
    }

    @Test func drawsTheTimer() async throws {
        let stage = try stage()
        defer { stage.panel.close() }
        let timer = try #require(stage.registry.modules[1] as? TimerModule), model = stage.model
        stage.registry.select("timer")
        model.adopt(timer)
        model.open()
        try await Task.sleep(for: .milliseconds(900))
        try capture(stage.panel, named: "timer-1choices")
        timer.beginTyping()
        try await Task.sleep(for: .milliseconds(700))
        try capture(stage.panel, named: "timer-2empty")
        _ = timer.handle(.text("1h30"))
        try await Task.sleep(for: .milliseconds(400))
        try capture(stage.panel, named: "timer-3typed")
        timer.endTyping()
        timer.beginFocus()
        try await Task.sleep(for: .milliseconds(700))
        try capture(stage.panel, named: "timer-4focus")
        model.close()
        timer.finish()
        model.setHasAlert(true)
        try await Task.sleep(for: .milliseconds(900))
        try capture(stage.panel, named: "timer-5break")
        timer.finish()
        try await Task.sleep(for: .milliseconds(900))
        try capture(stage.panel, named: "timer-6back")
        timer.reset()
    }

    @Test(arguments: [2, 6, 7]) func newFilesComeIntoView(count: Int) async throws {
        let folder = URL.temporaryDirectory.appending(path: "dock-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        func picture(_ name: String, _ color: NSColor) throws -> URL {
            let image = NSImage(size: NSSize(width: 200, height: 200), flipped: false) { color.setFill(); $0.fill(); return true }
            let url = folder.appending(path: name)
            try NSBitmapImageRep(data: image.tiffRepresentation!)!.representation(using: .png, properties: [:])!.write(to: url)
            return url
        }
        let shelf = ShelfModule(defaults: try #require(UserDefaults(suiteName: "mantle.tests.\(UUID().uuidString)")), workshop: folder.appending(path: "w"))
        shelf.add(try (1...count).map { try picture("old\($0).png", .systemBlue) })
        let stage = try stage(adding: [shelf]), window = stage.panel
        defer { window.close() }
        stage.registry.select(shelf.id)
        stage.model.adopt(shelf)
        stage.model.open()
        try await Task.sleep(for: .milliseconds(900))
        try capture(window, named: "dock\(count)-1before")
        func find(_ v: NSView) -> NSScrollView? { (v as? NSScrollView) ?? v.subviews.lazy.compactMap(find).first }
        let scroll = try #require(window.contentView.flatMap(find))
        if count == 7 {
            scroll.contentView.scroll(to: NSPoint(x: 60, y: 0))
            scroll.reflectScrolledClipView(scroll.contentView)
            try await Task.sleep(for: .milliseconds(300))
        }
        await shelf.perform(.toJPEG, on: [shelf.items[0].url])?.value
        #expect(shelf.items.count == count + 1 && shelf.items[0].url.pathExtension == "jpg")
        func distance() -> CGFloat { abs(scroll.contentView.bounds.minX - (scroll.documentView?.frame.minX ?? 0)) }
        try await Task.sleep(for: .milliseconds(900))
        for _ in 0..<100 where distance() >= 1 { try await Task.sleep(for: .milliseconds(50)) }
        #expect(distance() < 1)
        try capture(window, named: "dock\(count)-2after")
    }

    @Test func saysHowInstallingWent() async throws {
        let shelf = ShelfModule(defaults: try #require(UserDefaults(suiteName: "mantle.tests.\(UUID().uuidString)")))
        let stage = try stage(adding: [shelf]), app = URL(filePath: "/tmp/Photo Booth.app")
        defer { stage.panel.close() }
        let news: [(String, ShelfNews)] = [
            ("0installing", .installing("Photo Booth")), ("1installed", .installed(app)), ("2replace", .notInstalled(app, name: "Photo Booth", .exists, hadOld: false)), ("3open", .notInstalled(app, name: "Photo Booth", .isOpen, hadOld: false)),
            ("4permission", .notInstalled(app, name: "Photo Booth", .notAllowed, hadOld: false)), ("5failed", .notInstalled(app, name: "Photo Booth", .finder(-1), hadOld: true)),
            ("6noapp", .notInstalled(app, name: "Photo Booth", .noApp, hadOld: false)),
        ]
        for (name, item) in news {
            shelf.news.show(item, for: .seconds(30))
            stage.model.setHasAlert(true)
            try await Task.sleep(for: .milliseconds(900))
            #expect(stage.model.presentation == .peek)
            try capture(stage.panel, named: "install-\(name)")
        }
    }

    @Test func drawsWhatCanBeDoneWithAFile() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "Holiday.jpg")
        let image = try #require(NSImage(contentsOfFile: "/System/Library/CoreServices/DefaultDesktop.heic")?.tiffRepresentation.flatMap(NSBitmapImageRep.init(data:)))
        try #require(image.representation(using: .jpeg, properties: [:])).write(to: file)
        let shelf = ShelfModule(defaults: try #require(UserDefaults(suiteName: "mantle.tests.\(UUID().uuidString)")), workshop: folder.appending(path: "made"))
        let stage = try stage(adding: [shelf]), model = stage.model
        defer { stage.panel.close() }
        model.drop.destinations = ["com.apple.finder.Open-AirDrop", "net.blip.macos"].enumerated().map { index, app in
            let icon = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app).map { NSWorkspace.shared.icon(forFile: $0.path) } ?? NSWorkspace.shared.icon(for: .application)
            var rect = CGRect(x: 0, y: 0, width: 48, height: 48)
            return .init(id: app, title: ["AirDrop", "Blip"][index], icon: icon.cgImage(forProposedRect: &rect, context: nil, hints: nil))
        } + FileAction.available(for: [file]).map { .init(id: $0.rawValue, title: $0.title, icon: nil, symbol: $0.symbolName) }
        #expect(model.drop.destinations.count == 4 && model.drop.barWidth < FileDropModel.width)
        func move(_ x: CGFloat, _ y: CGFloat) {
            model.drop.moved(to: CGPoint(x: x, y: y), closed: model.geometry.notchRect.size, notchHeight: model.geometry.notchRect.height, isReadable: true)
            model.setHasFiles(model.drop.isActive)
        }
        move(0, 20)
        model.drop.preview = await FilePreview.load([file], title: "Holiday.jpg", size: CGSize(width: 340, height: 178), scale: 2)
        try await Task.sleep(for: .milliseconds(800))
        move(0, 220)
        try await Task.sleep(for: .milliseconds(400))
        #expect(model.drop.target == .send(2))
        try capture(stage.panel, named: "file-1compress")
        _ = model.drop.dropped()
        model.setHasFiles(false)
        await shelf.perform(.compress, on: [file])?.value
        model.setHasAlert(true)
        try await Task.sleep(for: .milliseconds(900))
        try capture(stage.panel, named: "file-2done")
        model.setHasAlert(false)
        stage.registry.select(shelf.id)
        model.adopt(shelf)
        model.open()
        model.drop.beginFromDock()
        try await Task.sleep(for: .milliseconds(1000))
        try capture(stage.panel, named: "file-3dock")
    }
}
