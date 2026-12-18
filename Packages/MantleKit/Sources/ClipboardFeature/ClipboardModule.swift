import AppKit
import MantleCore
import Observation
import SwiftUI

/// Clipboard history, kept in memory only and never written to disk.
@MainActor
@Observable
public final class ClipboardModule: NotchModule {
    public let id = "clipboard"
    public let title: LocalizedStringResource = "Clipboard"
    public let symbolName = "doc.on.clipboard"
    public let compactPriority: ActivityPriority? = nil

    static let sectionHeight: CGFloat = 24
    static let sectionSpacing: CGFloat = 10
    public let contentHeight = 96 + sectionHeight + sectionSpacing

    private(set) var history = ClipboardHistory()
    var section = ClipboardItem.Section.text
    var items: [ClipboardItem] { history.items.filter { $0.section == section } }
    /// Other files are rare, so their section shows only when needed.
    var sections: [ClipboardItem.Section] {
        let hasFiles = section == .files || history.items.contains { $0.section == .files }
        return hasFiles ? [.text, .images, .files] : [.text, .images]
    }
    @ObservationIgnored private let pasteboard: NSPasteboard
    @ObservationIgnored private var changeCount = 0
    @ObservationIgnored private var polling: Task<Void, Never>?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    public init(pasteboard: NSPasteboard = .general) { self.pasteboard = pasteboard }

    public let hasCompact = false
    public var compactLeading: some View { EmptyView() }
    public var compactTrailing: some View { EmptyView() }
    public var expanded: some View { ClipboardPanel(module: self) }

    public func start() {
        changeCount = pasteboard.changeCount
        let center = NSWorkspace.shared.notificationCenter
        observers = [
            center.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.stopPolling() }
            },
            center.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.startPolling() }
            },
        ]
        startPolling()
    }

    public func stop() {
        stopPolling()
        observers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        observers = []
        history.removeAll()
    }

    /// macOS posts no notification for pasteboard changes. Comparing the
    /// change count is cheap, and the tolerance lets the system batch wakeups.
    private func startPolling() {
        guard polling == nil else { return }
        polling = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(700), tolerance: .milliseconds(300))
                guard !Task.isCancelled, let self else { return }
                self.captureIfChanged()
            }
        }
    }

    private func stopPolling() {
        polling?.cancel()
        polling = nil
    }

    func captureIfChanged() {
        guard pasteboard.changeCount != changeCount else { return }
        changeCount = pasteboard.changeCount
        guard let content = PasteboardReader.read(pasteboard) else { return }
        history.insert(content)
        // Opens on what was just copied.
        if let latest = history.items.first { section = latest.section }
    }

    func copy(_ item: ClipboardItem) {
        PasteboardReader.write(item.content, to: pasteboard)
        changeCount = pasteboard.changeCount
        history.insert(item.content)
    }

    func remove(_ item: ClipboardItem) { history.remove(item.id) }
    func clear() { history.removeAll() }
}
