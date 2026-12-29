import AppKit
import MantleCore
import MantleDesign
import Observation
import SwiftUI

/// Clipboard history, kept in memory only and never written to disk.
@MainActor
@Observable
public final class ClipboardModule: NotchModule, KeyboardNavigable {
    public let id = "clipboard"
    public let title: LocalizedStringResource = "Clipboard"
    public let symbolName = "doc.on.clipboard"
    public let compactPriority: ActivityPriority? = nil

    public let contentHeight = PanelStyle.tileSize

    private(set) var history = ClipboardHistory()
    var section = ClipboardItem.Section.text {
        didSet { if section != oldValue, isKeyboardActive { highlighted = items.first?.id } }
    }
    /// The item the keyboard acts on.
    private(set) var highlighted: ClipboardItem.ID?
    private(set) var isKeyboardActive = false
    var items: [ClipboardItem] { items(in: section) }
    func items(in section: ClipboardItem.Section) -> [ClipboardItem] { history.items.filter { $0.section == section } }
    /// Other files are rare, so their section shows only when needed.
    var sections: [ClipboardItem.Section] {
        let hasFiles = section == .files || history.items.contains { $0.section == .files }
        return hasFiles ? [.text, .images, .colors, .files] : [.text, .images, .colors]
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
        let content = PasteboardReader.read(pasteboard)
        // Reading copied files raises the count, which is not a new copy.
        changeCount = pasteboard.changeCount
        guard let content, history.insert(content), !isKeyboardActive else { return }
        // Opens on what was just copied.
        if let latest = history.items.first { section = latest.section }
    }

    func copy(_ item: ClipboardItem) {
        PasteboardReader.write(item.content, to: pasteboard)
        changeCount = pasteboard.changeCount
        history.insert(item.content)
    }

    func remove(_ item: ClipboardItem) {
        let index = items.firstIndex { $0.id == item.id }
        history.remove(item.id)
        guard highlighted == item.id, let index else { return }
        // The next item takes its place, so several can be deleted in a row.
        let rest = items
        highlighted = rest.isEmpty ? nil : rest[min(index, rest.count - 1)].id
    }

    func clearSection() {
        history.removeAll(in: section)
        highlighted = nil
    }

    func clear() {
        history.removeAll()
        highlighted = nil
    }

    // MARK: Keyboard

    public func setKeyboardActive(_ isActive: Bool) {
        if isActive {
            // Always starts at the latest copy, even one made a moment ago.
            captureIfChanged()
            if let latest = history.items.first { section = latest.section }
        }
        isKeyboardActive = isActive
        highlighted = isActive ? items.first?.id : nil
    }

    public func handle(_ key: NotchKey) -> Bool {
        let items = items
        let index = items.firstIndex { $0.id == highlighted }
        switch key {
        case .up, .down:
            guard !items.isEmpty else { return false }
            let next = index.map { $0 + (key == .down ? 1 : -1) } ?? 0
            highlighted = items[min(max(next, 0), items.count - 1)].id
        case .left, .right:
            let sections = sections
            guard let current = sections.firstIndex(of: section) else { return false }
            section = sections[min(max(current + (key == .right ? 1 : -1), 0), sections.count - 1)]
        case .confirm:
            guard let index else { return false }
            copy(items[index])
            return true
        case .delete:
            if let index { remove(items[index]) }
        case .text: break
        }
        return false
    }
}
