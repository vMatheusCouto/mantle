import AppKit
import MantleCore
import SwiftUI

/// Keeps one notch panel per connected display in sync with screen changes.
@MainActor
public final class NotchScreenCoordinator {
    /// Largest area the notch may grow into, anchored at the top center.
    /// The panel keeps this size, so animations never resize a window.
    public static let canvasSize = CGSize(width: 560, height: 270)

    private struct Display {
        let panel: NotchPanel
        let model: NotchModel
        var backdrop: BackdropPanel?
    }

    private var displays: [CGDirectDisplayID: Display] = [:]
    private let settings: MantleSettings
    private let makeContent: @MainActor (NotchModel) -> AnyView
    private var observer: NSObjectProtocol?
    private var spaceObserver: NSObjectProtocol?
    private lazy var fileDrags = FileDragMonitor { [weak self] in
        self?.filesMoved(to: $0)
    } ended: { [weak self] in
        // The notch hears about a drop just after the button comes up.
        self?.displays.values.forEach { $0.model.drop.end(after: .milliseconds(300)) }
    }
    private var keyboard: (panel: KeyboardPanel, model: NotchModel, module: any KeyboardNavigable)?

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
        // Also posted as an app enters or leaves full screen.
        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateFullScreen() }
        }
        observeSettings()
        rebuild()
        fileDrags.start()
    }

    private func filesMoved(to point: NSPoint) {
        for display in displays.values {
            let model = display.model, notch = model.geometry.notchRect
            model.drop.moved(
                to: CGPoint(x: point.x - notch.midX, y: notch.maxY - point.y),
                closed: model.presentation == .files ? notch.size : model.bodySize,
                notchHeight: notch.height,
                isReadable: false
            )
            model.drop.followsOutsideDrag()
        }
    }

    public func stop() {
        endKeyboard()
        fileDrags.stop()
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        if let spaceObserver { NSWorkspace.shared.notificationCenter.removeObserver(spaceObserver) }
        spaceObserver = nil
        for display in displays.values {
            display.panel.close()
            display.backdrop?.close()
        }
        displays.removeAll()
    }

    /// Opens or closes the notch on the display with the pointer.
    public func toggle() {
        guard let model = pointedDisplay?.model else { return }
        if model.presentation == .expanded { model.close() } else { model.open() }
    }

    /// Opens the notch and closes it again, unless someone is using it by then.
    public func introduce() {
        guard let model = pointedDisplay?.model else { return }
        model.open()
        Task { [weak model] in
            try? await Task.sleep(for: .seconds(2.5))
            guard let model, !model.isPointerInside else { return }
            model.close()
        }
    }

    /// Leaves the screen to the setup, which shows a notch of its own.
    public var isAway = false {
        didSet {
            for display in displays.values {
                if isAway { display.model.close() }
                display.panel.isAway = isAway
            }
        }
    }

    /// Whether a closed notch is on screen to show something beside it.
    public var hasClosedNotch: Bool {
        !isAway && displays.values.contains { $0.model.presentation != .expanded && $0.model.presentation != .files }
    }

    private var pointedDisplay: Display? {
        let pointed = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) }
        return pointed?.displayID.flatMap { displays[$0] } ?? displays.values.first
    }

    /// Opens the notch on one module and lets the keyboard control it until
    /// the notch closes. Closes it if the keyboard already does.
    public func toggleKeyboard(for module: any NotchModule & KeyboardNavigable, in registry: ModuleRegistry) {
        if let keyboard { return keyboard.model.close() }
        takeKeyboard(for: module, in: registry)
    }

    /// Lets the keyboard control one module of the notch.
    public func takeKeyboard(for module: any NotchModule & KeyboardNavigable, in registry: ModuleRegistry) {
        endKeyboard()
        guard let display = pointedDisplay, registry.panelModules.contains(where: { $0.id == module.id }) else { return }
        let model = display.model
        registry.select(module.id)
        module.setKeyboardActive(true)
        // Known before opening, so the panel opens at its final size.
        model.adopt(module)
        model.open()

        let panel = KeyboardPanel()
        panel.onKey = { [weak model, weak module] key in
            // Another tab may have been picked with the pointer.
            guard let model, let module, registry.selectedModule === module else { return }
            if module.handle(key) { model.close() }
        }
        panel.onCancel = { [weak model] in model?.close() }
        panel.setFrameOrigin(NSPoint(x: display.panel.frame.midX, y: display.panel.frame.maxY - 1))
        keyboard = (panel, model, module)
        model.isHeld = true
        panel.makeKeyAndOrderFront(nil)
        observeKeyboard(of: model)
    }

    private func observeKeyboard(of model: NotchModel) {
        let isOpen = withObservationTracking { model.presentation == .expanded } onChange: { [weak self] in
            Task { @MainActor in
                guard let self, self.keyboard?.model === model else { return }
                self.observeKeyboard(of: model)
            }
        }
        if !isOpen { endKeyboard() }
    }

    /// Hands the keyboard back and leaves the notch open.
    public func releaseKeyboard() { endKeyboard() }

    private func endKeyboard() {
        guard let (panel, model, module) = keyboard else { return }
        keyboard = nil
        model.isHeld = false
        panel.onCancel = {}
        panel.close()
        module.setKeyboardActive(false)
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
                panel.isAway = isAway
                displays[id] = Display(panel: panel, model: model)
                observeBackdrop(of: model, id: id)
            }
        }

        for (id, display) in displays where !live.contains(id) {
            if keyboard?.model === display.model { endKeyboard() }
            display.panel.close()
            display.backdrop?.close()
            displays[id] = nil
        }
        updateFullScreen()
    }

    private func updateFullScreen() {
        let fullScreen = FullScreenSpaces.displays()
        for (id, display) in displays {
            let isFullScreen = fullScreen.contains(id)
            if display.model.isFullScreen != isFullScreen { display.model.isFullScreen = isFullScreen }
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
