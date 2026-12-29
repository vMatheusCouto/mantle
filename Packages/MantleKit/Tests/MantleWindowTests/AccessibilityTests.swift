import AppKit
import Testing

@MainActor
struct ClosedNotchAccessibilityTests {
    @Test func closedNotchIsOneButtonThatOpens() async throws {
        let stage = try NotchStage()
        defer { stage.panel.close() }
        let root = try #require(stage.panel.contentView)
        for isActive in [true, false] {
            stage.model.setHasActivity(isActive)
            try await Task.sleep(for: .milliseconds(500))
            let buttons = spokenElements(in: root).filter { $0.role == "AXButton" }
            #expect(buttons.count == 1)
            #expect(buttons.first?.name?.isEmpty == false)
            let press = NSSelectorFromString("accessibilityPerformPress")
            let button = try #require(buttons.first?.element)
            try #require(button.responds(to: press))
            _ = button.perform(press)
            try await Task.sleep(for: .milliseconds(500))
            #expect(stage.model.presentation == .expanded)
            stage.model.close()
        }
    }
}

/// Everything assistive software finds below a view, with its spoken name.
@MainActor
private func spokenElements(in root: NSView) -> [(role: String, name: String?, element: NSObject)] {
    var found: [(role: String, name: String?, element: NSObject)] = []
    func read(_ name: String, from element: NSObject) -> Any? {
        let selector = NSSelectorFromString(name)
        return element.responds(to: selector) ? element.perform(selector)?.takeUnretainedValue() : nil
    }
    func visit(_ element: NSObject, depth: Int) {
        guard depth < 40 else { return }
        if let role = read("accessibilityRole", from: element) as? String {
            let names = ["accessibilityLabel", "accessibilityTitle"].compactMap { read($0, from: element) as? String }
            found.append((role, names.first { !$0.isEmpty }, element))
        }
        (read("accessibilityChildren", from: element) as? [NSObject] ?? []).forEach { visit($0, depth: depth + 1) }
    }
    // SwiftUI builds its accessibility elements only once assistive software asks.
    let enable = NSSelectorFromString("accessibilitySetValue:forAttribute:")
    _ = NSApplication.shared.perform(enable, with: true as NSNumber, with: "AXEnhancedUserInterface")
    RunLoop.main.run(until: .now + 0.2)
    visit(root, depth: 0)
    return found
}

/// Fails for every control VoiceOver would announce without a name.
@MainActor
func expectSpokenNames(in root: NSView, panel: String, atLeast count: Int = 2) async throws {
    let interactive = ["AXButton", "AXSlider", "AXCheckBox", "AXLink", "AXImage", "AXProgressIndicator", "AXBusyIndicator"]
    var controls = spokenElements(in: root).filter { interactive.contains($0.role) }
    // Views that appear with an animation can take longer on a busy Mac.
    let deadline = Date.now + 20
    while controls.count < count, Date.now < deadline {
        try await Task.sleep(for: .milliseconds(500))
        controls = spokenElements(in: root).filter { interactive.contains($0.role) }
    }
    for control in controls {
        #expect(control.name != nil, "\(panel): \(control.role) has no name")
    }
    #expect(controls.count >= count, "\(panel): no controls found")
}
