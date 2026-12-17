import CoreGraphics
import Testing
@testable import MantleCore

struct NotchGeometryTests {
    @Test func hardwareNotchIsCenteredBetweenAuxiliaryAreas() {
        let geometry = NotchGeometry(
            screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 982),
            safeAreaTop: 38,
            auxiliaryLeftWidth: 662,
            auxiliaryRightWidth: 662,
            menuBarHeight: 38
        )
        #expect(geometry.hasHardwareNotch)
        #expect(geometry.notchRect == CGRect(x: 662, y: 944, width: 188, height: 38))
    }

    @Test func displayWithoutNotchGetsVirtualNotch() {
        let geometry = NotchGeometry(
            screenFrame: CGRect(x: 1512, y: 0, width: 2560, height: 1440),
            safeAreaTop: 0,
            auxiliaryLeftWidth: nil,
            auxiliaryRightWidth: nil,
            menuBarHeight: 24,
            fallbackWidth: 200
        )
        #expect(!geometry.hasHardwareNotch)
        #expect(geometry.notchRect == CGRect(x: 2692, y: 1416, width: 200, height: 24))
    }
}
