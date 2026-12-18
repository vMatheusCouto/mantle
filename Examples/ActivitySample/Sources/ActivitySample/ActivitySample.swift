import AppKit
import MantleSDK
import SwiftUI

/// Shows a pretend export in the Mantle notch. Run it with `swift run`.
@main
struct ActivitySample: App {
    @State private var export = Export()

    init() {
        // A package has no app bundle, so ask for a Dock icon and focus.
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate()
    }

    var body: some Scene {
        Window("Activity Sample", id: "main") {
            Form {
                ProgressView(value: export.progress) { Text("Export") }
                if let problem = export.problem {
                    Text(problem).foregroundStyle(.secondary)
                }
                Button(export.isRunning ? "Cancel" : "Start") {
                    if export.isRunning { export.cancel() } else { export.start() }
                }
            }
            .formStyle(.grouped)
            .frame(width: 360, height: 200)
        }
        .windowResizability(.contentSize)
    }
}

@MainActor
@Observable
final class Export {
    private(set) var progress = 0.0
    private(set) var isRunning = false
    private(set) var problem: String?
    private let mantle = MantleClient()
    private var work: Task<Void, Never>?

    func start() {
        isRunning = true
        problem = nil
        work = Task {
            for step in 0...20 {
                guard !Task.isCancelled else { break }
                progress = Double(step) / 20
                await show(step: step)
                try? await Task.sleep(for: .milliseconds(400))
            }
            // The export works the same whether or not Mantle is there.
            try? await mantle.end("export")
            isRunning = false
        }
    }

    func cancel() { work?.cancel() }

    private func show(step: Int) async {
        do {
            // Publishing again with the same identifier updates the activity.
            try await mantle.publish(Activity(
                id: "export",
                title: "Exporting Video",
                subtitle: "Step \(step) of 20",
                symbolName: "film",
                progress: .determinate(progress),
                staleAfter: 30
            ))
        } catch {
            problem = error.localizedDescription
        }
    }
}
