import AppKit
import MantleCore
import SwiftUI

/// Hosts the notch content and reports hover over its visible body only.
///
/// Uses a tracking area instead of a global event monitor, so no work happens
/// while the pointer is elsewhere.
final class NotchHostingView<Content: View>: NSHostingView<Content> {
    private let model: NotchModel
    private var hoverArea: NSTrackingArea?
    private var isPointerInside = false

    init(model: NotchModel, rootView: Content) {
        self.model = model
        super.init(rootView: rootView)
        sizingOptions = []
        safeAreaRegions = []
        observeBody()
    }

    @available(*, unavailable)
    required init(rootView: Content) { fatalError("init(rootView:) is unavailable") }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private var bodyRect: NSRect {
        let size = model.hoverSize, leading = model.hoverLeading
        // Reaches past the top so the very edge of the screen counts as inside.
        let rect = NSRect(x: bounds.midX - size.width / 2 - leading, y: 0, width: size.width + leading, height: size.height)
        return isFlipped
            ? NSRect(x: rect.minX, y: -2, width: rect.width, height: rect.height + 2)
            : NSRect(x: rect.minX, y: bounds.maxY - rect.height, width: rect.width, height: rect.height + 2)
    }

    private func observeBody() {
        withObservationTracking {
            _ = model.hoverSize
            _ = model.hoverLeading
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.updateTrackingAreas()
                self?.observeBody()
            }
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverArea { removeTrackingArea(hoverArea) }
        let area = NSTrackingArea(
            rect: bodyRect,
            options: [.mouseEnteredAndExited, .activeAlways, .enabledDuringMouseDrag],
            owner: self
        )
        addTrackingArea(area)
        hoverArea = area
        syncPointer()
    }

    /// Replacing a tracking area can swallow an enter or exit event.
    private func syncPointer() {
        guard let window else { return }
        setPointerInside(bodyRect.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil)))
    }

    override func mouseEntered(with event: NSEvent) {
        guard event.trackingArea === hoverArea else { return super.mouseEntered(with: event) }
        setPointerInside(true)
    }

    override func mouseExited(with event: NSEvent) {
        guard event.trackingArea === hoverArea else { return super.mouseExited(with: event) }
        setPointerInside(false)
    }

    private func setPointerInside(_ isInside: Bool) {
        guard isInside != isPointerInside else { return }
        isPointerInside = isInside
        if isInside { model.pointerEntered() } else { model.pointerExited() }
    }
}
