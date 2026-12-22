import AppKit
import MantleCore
import Testing
@testable import MantleWindow

@MainActor
struct FullScreenTests {
    private func model(hasNotch: Bool) throws -> NotchModel {
        let defaults = try #require(UserDefaults(suiteName: "mantle.tests.\(UUID().uuidString)"))
        return NotchModel(
            geometry: NotchGeometry(
                screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 982),
                safeAreaTop: hasNotch ? 38 : 0,
                auxiliaryLeftWidth: hasNotch ? 662 : nil,
                auxiliaryRightWidth: hasNotch ? 662 : nil,
                menuBarHeight: 38
            ),
            settings: MantleSettings(defaults: defaults)
        )
    }

    @Test func activitiesHideUntilThePointerArrives() throws {
        let model = try model(hasNotch: true)
        model.setHasActivity(true)
        #expect(model.presentation == .compact)
        model.isFullScreen = true
        #expect(model.presentation == .idle && !model.isHidden)
        model.pointerEntered()
        #expect(model.presentation == .compact)
        model.pointerExited()
        #expect(model.presentation == .idle)
        model.open()
        #expect(model.presentation == .expanded)
        model.close()
        model.isFullScreen = false
        #expect(model.presentation == .compact)
    }

    @Test func aDrawnNotchLeavesEntirely() throws {
        let model = try model(hasNotch: false)
        #expect(!model.isHidden)
        model.isFullScreen = true
        #expect(model.isHidden)
        model.setHasActivity(true)
        #expect(model.isHidden)
        model.setHasAlert(true)
        #expect(!model.isHidden)
        model.setHasAlert(false)
        model.pointerEntered()
        #expect(!model.isHidden)
    }

    @Test func findsTheDisplaysOfFullScreenApps() {
        let list: [[String: Any]] = [
            ["Display Identifier": "A", "Current Space": ["type": 0]],
            ["Display Identifier": "B", "Current Space": ["type": 4]],
        ]
        #expect(FullScreenSpaces.identifiers(in: list) == ["B"])
        #expect(FullScreenSpaces.identifiers(in: []).isEmpty)
    }
}
