import AppKit
import SwiftUI

/// Keeps one notch panel per connected display in sync with screen changes.
@MainActor
public final class NotchScreenCoordinator {
    /// Largest area the notch may grow into, anchored at the top center.
    public static let canvasSize = CGSize(width: 680, height: 260)

    private var panels: [CGDirectDisplayID: NotchPanel] = [:]
    private let makeContent: @MainActor (NSScreen) -> AnyView
    private var observer: NSObjectProtocol?

    public init<Content: View>(@ViewBuilder content: @escaping @MainActor (NSScreen) -> Content) {
        self.makeContent = { AnyView(content($0)) }
    }

    public func start() {
        rebuild()
        observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.rebuild() }
        }
    }

    public func stop() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        panels.values.forEach { $0.close() }
        panels.removeAll()
    }

    private func rebuild() {
        let screens = NSScreen.screens.compactMap { screen in screen.displayID.map { ($0, screen) } }
        let live = Set(screens.map(\.0))

        for (id, panel) in panels where !live.contains(id) {
            panel.close()
            panels[id] = nil
        }

        for (id, screen) in screens {
            let frame = Self.canvasFrame(on: screen)
            if let panel = panels[id] {
                panel.setFrame(frame, display: true)
            } else {
                let panel = NotchPanel(contentRect: frame)
                panel.contentView = NSHostingView(rootView: makeContent(screen))
                panel.orderFrontRegardless()
                panels[id] = panel
            }
        }
    }

    private static func canvasFrame(on screen: NSScreen) -> NSRect {
        let notch = screen.notchGeometry.notchRect
        return NSRect(
            x: notch.midX - canvasSize.width / 2,
            y: screen.frame.maxY - canvasSize.height,
            width: canvasSize.width,
            height: canvasSize.height
        )
    }
}
