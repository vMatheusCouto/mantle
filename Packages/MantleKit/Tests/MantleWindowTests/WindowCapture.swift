import AppKit
import Testing

/// Saves what the window server shows, including Liquid Glass.
@MainActor
func capture(_ window: NSWindow, named name: String) throws {
    guard let directory = ProcessInfo.processInfo.environment["MANTLE_SNAPSHOT_DIR"] else { return }
    let path = URL(filePath: directory).appending(path: "\(name).png").path
    let process = try Process.run(
        URL(filePath: "/usr/sbin/screencapture"),
        arguments: ["-x", "-o", "-l", String(window.windowNumber), path]
    )
    process.waitUntilExit()
    #expect(process.terminationStatus == 0)
}
