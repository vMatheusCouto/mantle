import AppKit
import MantleCore
import SwiftUI
import Testing
@testable import MantleWindow

@MainActor
struct NotchSurfaceTests {
    private func makeModel() throws -> NotchModel {
        let defaults = try #require(UserDefaults(suiteName: "mantle.tests.\(UUID().uuidString)"))
        let geometry = NotchGeometry(
            screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 982),
            safeAreaTop: 38,
            auxiliaryLeftWidth: 662,
            auxiliaryRightWidth: 662,
            menuBarHeight: 38
        )
        return NotchModel(geometry: geometry, settings: MantleSettings(defaults: defaults))
    }

    private func render(_ model: NotchModel, named name: String) throws -> NSBitmapImageRep {
        let view = NotchSurface(model: model) {
            HStack {
                Image(systemName: "timer")
                Spacer()
                Text("4:59").monospacedDigit()
            }
            .padding(.horizontal, 8)
        } expanded: {
            Text("Expanded").frame(maxWidth: .infinity, maxHeight: .infinity)
        } tabBar: {
            EmptyView()
        }
        .frame(width: 680, height: 260)
        let image = try #require(ImageRenderer(content: view).cgImage)
        let bitmap = NSBitmapImageRep(cgImage: image)
        if let directory = ProcessInfo.processInfo.environment["MANTLE_SNAPSHOT_DIR"] {
            let data = try #require(bitmap.representation(using: .png, properties: [:]))
            try data.write(to: URL(filePath: directory).appending(path: "\(name).png"))
        }
        return bitmap
    }

    private func isOpaque(_ bitmap: NSBitmapImageRep, _ x: Int, _ y: Int) -> Bool {
        (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.99
    }

    @Test func idleBodyCoversTheHardwareNotch() throws {
        let bitmap = try render(makeModel(), named: "idle")
        #expect(isOpaque(bitmap, 340 - 92, 18))
        #expect(isOpaque(bitmap, 340 + 92, 18))
        #expect(!isOpaque(bitmap, 340 - 104, 18))
        #expect(!isOpaque(bitmap, 340, 42))
    }

    @Test func compactExtendsToBothSides() throws {
        let model = try makeModel()
        model.setHasActivity(true)
        let bitmap = try render(model, named: "compact")
        #expect(isOpaque(bitmap, 340 - 130, 18))
        #expect(isOpaque(bitmap, 340 + 130, 18))
        #expect(!isOpaque(bitmap, 340, 42))
    }

    @Test func expandedFillsThePanelAndLeavesTheRestClear() throws {
        let model = try makeModel()
        model.open()
        let bitmap = try render(model, named: "expanded")
        let size = model.bodySize
        let left = 340 - Int(size.width / 2)
        let right = 340 + Int(size.width / 2)
        #expect(isOpaque(bitmap, left + 4, 100))
        #expect(isOpaque(bitmap, right - 4, 100))
        #expect(!isOpaque(bitmap, 340, Int(size.height) + 8))
        #expect(!isOpaque(bitmap, left - 8, 100))
    }
}
