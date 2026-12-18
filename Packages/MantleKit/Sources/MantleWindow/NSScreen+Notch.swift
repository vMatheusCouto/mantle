import AppKit
import MantleCore

extension NSScreen {
    /// Notch geometry for this display, or a virtual notch when it has none.
    public var notchGeometry: NotchGeometry {
        let menuBar = frame.maxY - visibleFrame.maxY
        return NotchGeometry(
            screenFrame: frame,
            safeAreaTop: safeAreaInsets.top,
            auxiliaryLeftWidth: auxiliaryTopLeftArea?.width,
            auxiliaryRightWidth: auxiliaryTopRightArea?.width,
            menuBarHeight: menuBar > 0 ? menuBar : NSStatusBar.system.thickness
        )
    }

    /// Stable identifier for the physical display.
    public var displayID: CGDirectDisplayID? {
        deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }
}
