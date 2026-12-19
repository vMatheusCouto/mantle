import AppKit

/// Reports where a file is while it is dragged in any app, so the notch can
/// answer before the file reaches it. Mouse events need no permission.
@MainActor
final class FileDragMonitor {
    private let moved: (NSPoint) -> Void
    private let ended: () -> Void
    private var monitor: Any?
    private let pasteboard = NSPasteboard(name: .drag)
    private var changeCount: Int
    private var isDraggingFiles = false

    init(moved: @escaping (NSPoint) -> Void, ended: @escaping () -> Void) {
        self.moved = moved
        self.ended = ended
        changeCount = pasteboard.changeCount
    }

    func start() {
        guard monitor == nil else { return }
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDragged, .leftMouseUp]) { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event.type) }
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    private func handle(_ type: NSEvent.EventType) {
        guard type == .leftMouseDragged else {
            if isDraggingFiles { ended() }
            isDraggingFiles = false
            return
        }
        if pasteboard.changeCount != changeCount {
            changeCount = pasteboard.changeCount
            isDraggingFiles = pasteboard.types?.contains(.fileURL) ?? false
        }
        if isDraggingFiles { moved(NSEvent.mouseLocation) }
    }
}
