import AppKit
import MantleCore
import SwiftUI

/// Keeps one notch panel per connected display in sync with screen changes.
@MainActor
public final class NotchScreenCoordinator {
    /// Largest area the notch may grow into, anchored at the top center.
    /// The panel keeps this size, so animations never resize a window.
    public static let canvasSize = CGSize(width: 480, height: 270)

    private struct Display {
        let panel: NotchPanel
        let model: NotchModel
        var backdrop: BackdropPanel?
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
        for display in displays.values {
            display.panel.close()
            display.backdrop?.close()
        }
        displays.removeAll()
    }

    /// Opens or closes the notch on the display with the pointer.
    public func toggle() {
        let pointed = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) }
        guard let model = (pointed?.displayID.flatMap { displays[$0] } ?? displays.values.first)?.model else { return }
        if model.presentation == .expanded { model.close() } else { model.open() }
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
                display.backdrop?.setFrame(Self.backdropFrame(for: geometry, on: screen), display: true)
            } else {
                let model = NotchModel(geometry: geometry, settings: settings)
                let panel = NotchPanel(contentRect: frame)
                panel.contentView = NotchHostingView(model: model, rootView: makeContent(model))
                panel.setFrame(frame, display: true)
                panel.orderFrontRegardless()
                displays[id] = Display(panel: panel, model: model)
                observeBackdrop(of: model, id: id)
            }
        }

        for (id, display) in displays where !live.contains(id) {
            display.panel.close()
            display.backdrop?.close()
            displays[id] = nil
        }
    }

    private func observeBackdrop(of model: NotchModel, id: CGDirectDisplayID) {
        let isShown = withObservationTracking {
            _ = settings.backgroundBlurStrength
            return settings.blursBackground && model.presentation == .expanded
                && !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self, self.displays[id]?.model === model else { return }
                self.observeBackdrop(of: model, id: id)
            }
        }
        if let backdrop = displays[id]?.backdrop, backdrop.strength != settings.backgroundBlurStrength {
            backdrop.close()
            displays[id]?.backdrop = nil
        }
        // Created on first use, so leaving the option off allocates nothing.
        if isShown, displays[id]?.backdrop == nil,
           let screen = NSScreen.screens.first(where: { $0.displayID == id }) {
            displays[id]?.backdrop = BackdropPanel(
                contentRect: Self.backdropFrame(for: model.geometry, on: screen),
                strength: settings.backgroundBlurStrength
            )
        }
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        displays[id]?.backdrop?.setShown(isShown, animated: !reduceMotion)
    }

    private static func backdropFrame(for geometry: NotchGeometry, on screen: NSScreen) -> NSRect {
        let size = BackdropPanel.size
        return NSRect(
            x: geometry.notchRect.midX - size.width / 2,
            y: screen.frame.maxY - size.height,
            width: size.width,
            height: size.height
        )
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
