import AppKit
import CalendarFeature
import MantleCore
import MantleWindow
import StatusFeature
import SwiftUI

/// Shows the setup over the display with the notch, and leaves it as it was.
@MainActor
public final class SetupStage {
    private var window: StageWindow?
    private var observer: NSObjectProtocol?

    public init() {}

    public var isShown: Bool { window != nil }

    /// - Parameter onFinish: Called as the stage starts to clear.
    public func show(
        settings: MantleSettings, registry: ModuleRegistry, calendar: CalendarModule, levels: LevelsModule,
        onFinish: @escaping () -> Void
    ) {
        if let window { return window.makeKeyAndOrderFront(nil) }
        guard let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? .main else { return }
        let notch = StageNotch(geometry: screen.notchGeometry)
        let window = StageWindow(frame: screen.frame)
        let finish = { [weak self] in
            guard let self, self.window != nil else { return }
            onFinish()
            self.clear()
        }
        window.onClose = finish
        let content = NSHostingView(rootView: SetupView(
            settings: settings, registry: registry, calendar: calendar, levels: levels, notch: notch,
            onAsk: { [weak window] in window?.isAside = $0 }, onFinish: finish
        ))
        content.sizingOptions = []
        content.safeAreaRegions = []
        window.contentView = content
        self.window = window
        observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let window = self?.window, let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? .main else { return }
                window.setFrame(screen.frame, display: true)
                notch.model.update(geometry: screen.notchGeometry)
            }
        }
        window.alphaValue = 0
        // macOS may refuse to activate Mantle while another app is in use.
        window.orderFrontRegardless()
        NSApp.activate()
        window.makeKey()
        fade(window, to: 1, duration: 0.6)
    }

    private func clear() {
        guard let window else { return }
        self.window = nil
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        window.ignoresMouseEvents = true
        fade(window, to: 0, duration: 0.8) { window.close() }
    }

    private func fade(_ window: NSWindow, to alpha: CGFloat, duration: TimeInterval, completion: @escaping @MainActor () -> Void = {}) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            window.animator().alphaValue = alpha
        } completionHandler: {
            MainActor.assumeIsolated { completion() }
        }
    }
}

final class StageWindow: NSWindow {
    var onClose: () -> Void = {}
    /// Above the menu bar and the Dock, but below what macOS asks.
    var isAside = false { didSet { level = isAside ? .normal : .mainMenu + 1 } }

    init(frame: NSRect) {
        super.init(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovable = false
        level = .mainMenu + 1
        // Otherwise clicks would reach the desktop where it shows through.
        ignoresMouseEvents = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        collectionBehavior = [.moveToActiveSpace, .ignoresCycle]
        title = String(localized: "Welcome to Mantle")
    }

    // Keeps the glass lit while System Settings is in front. If AppKit stops
    // calling these, the buttons only dim for that time.
    @objc(_hasActiveAppearance) private func drawsAsActive() -> Bool { true }
    @objc(_hasKeyAppearance) private func drawsAsKey() -> Bool { true }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    // Reaches behind the notch.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    override func performClose(_ sender: Any?) { onClose() }
}
