import AppKit
import MantleCore
import SwiftUI

/// Keeps one notch panel per connected display in sync with screen changes.
@MainActor
public final class NotchScreenCoordinator {
    /// Largest area the notch may grow into, anchored at the top center.
    /// The panel keeps this size, so animations never resize a window.
    public static let canvasSize = CGSize(width: 680, height: 260)

    private struct Display {
        let panel: NotchPanel
        let model: NotchModel
    }

    private var displays: [CGDirectDisplayID: Display] = [:]
    private let settings: MantleSettings
    private let makeContent: @MainActor (NotchModel) -> AnyView
    private var observer: NSObjectProtocol?

    public init<Content: View>(
        settings: MantleSettings,
        @ViewBuilder content: @escaping @MainActor (NotchModel) -> Content
    ) {
        self.settings = settings
        self.makeContent = { AnyView(content($0)) }
    }

    public func start() {
        guard observer == nil else { return }
        observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.rebuild() }
        }
        observeSettings()
        rebuild()
    }

    public func stop() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        displays.values.forEach { $0.panel.close() }
        displays.removeAll()
    }

    private func observeSettings() {
        withObservationTracking {
            _ = settings.showsOnDisplaysWithoutNotch
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self, self.observer != nil else { return }
                self.rebuild()
                self.observeSettings()
            }
        }
    }

    private func rebuild() {
        var live: Set<CGDirectDisplayID> = []
        for screen in NSScreen.screens {
            guard let id = screen.displayID else { continue }
            let geometry = screen.notchGeometry
            guard geometry.hasHardwareNotch || settings.showsOnDisplaysWithoutNotch else { continue }
            live.insert(id)

            let frame = Self.canvasFrame(for: geometry, on: screen)
            if let display = displays[id] {
                display.model.update(geometry: geometry)
                display.panel.setFrame(frame, display: true)
            } else {
                let model = NotchModel(geometry: geometry, settings: settings)
                let panel = NotchPanel(contentRect: frame)
                panel.contentView = NotchHostingView(model: model, rootView: makeContent(model))
                panel.setFrame(frame, display: true)
                panel.orderFrontRegardless()
                displays[id] = Display(panel: panel, model: model)
            }
        }

        for (id, display) in displays where !live.contains(id) {
            display.panel.close()
            displays[id] = nil
        }
    }

    private static func canvasFrame(for geometry: NotchGeometry, on screen: NSScreen) -> NSRect {
        NSRect(
            x: geometry.notchRect.midX - canvasSize.width / 2,
            y: screen.frame.maxY - canvasSize.height,
            width: canvasSize.width,
            height: canvasSize.height
        )
    }
}
