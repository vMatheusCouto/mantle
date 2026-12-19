import AppKit
import SwiftUI

/// Handles clicks and drags on a tile. SwiftUI's own drag starts with a
/// single item, and this needs to carry every selected file.
struct FileDragSource: NSViewRepresentable {
    /// Called as a drag begins. Returns the files to carry.
    let files: () -> [URL]
    let onDragEnd: () -> Void
    let onClick: (_ modifiers: NSEvent.ModifierFlags, _ count: Int) -> Void

    func makeNSView(context: Context) -> FileDragView { FileDragView() }

    func updateNSView(_ view: FileDragView, context: Context) {
        view.files = files
        view.onDragEnd = onDragEnd
        view.onClick = onClick
    }
}

final class FileDragView: NSView {
    var files: () -> [URL] = { [] }
    var onDragEnd: () -> Void = {}
    var onClick: (NSEvent.ModifierFlags, Int) -> Void = { _, _ in }
    private var pressed: NSEvent?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func isAccessibilityElement() -> Bool { false }

    /// Leaves secondary clicks to the context menu below.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let event = NSApp.currentEvent else { return super.hitTest(point) }
        let isSecondary = event.type == .rightMouseDown || event.type == .rightMouseUp
            || (event.type == .leftMouseDown && event.modifierFlags.contains(.control))
        return isSecondary ? nil : super.hitTest(point)
    }

    override func mouseDown(with event: NSEvent) { pressed = event }

    override func mouseUp(with event: NSEvent) {
        guard pressed != nil else { return }
        pressed = nil
        onClick(event.modifierFlags, event.clickCount)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = pressed else { return }
        let distance = hypot(event.locationInWindow.x - start.locationInWindow.x, event.locationInWindow.y - start.locationInWindow.y)
        guard distance > 4 else { return }
        pressed = nil
        let items = files().enumerated().map { index, url in
            let item = NSDraggingItem(pasteboardWriter: url as NSURL)
            let offset = CGFloat(min(index, 4)) * 4
            let frame = NSRect(x: bounds.midX - 32 + offset, y: bounds.midY - 32 - offset, width: 64, height: 64)
            item.setDraggingFrame(frame, contents: NSWorkspace.shared.icon(forFile: url.path))
            return item
        }
        guard !items.isEmpty else { return }
        FileDragSession.begin(items, with: start, from: self, onEnd: onDragEnd)
    }
}

/// Outlives the tile, which goes away when the notch closes during a drag.
@MainActor
private final class FileDragSession: NSObject, NSDraggingSource {
    private static var current: FileDragSession?
    private var onEnd: () -> Void = {}

    static func begin(_ items: [NSDraggingItem], with event: NSEvent, from view: NSView, onEnd: @escaping () -> Void) {
        let source = FileDragSession()
        source.onEnd = onEnd
        current = source
        let session = view.beginDraggingSession(with: items, event: event, source: source)
        if items.count > 1 { session.draggingFormation = .stack }
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        // Files stay where they are.
        .copy
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        onEnd()
        Self.current = nil
    }
}
