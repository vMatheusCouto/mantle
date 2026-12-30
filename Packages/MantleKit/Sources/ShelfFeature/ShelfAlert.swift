import AppKit
import MantleDesign
import SwiftUI

enum ShelfNews: Sendable, Equatable {
    /// The name is nil for several files.
    case made(String?, count: Int, FileAction)
    case copied(String?, count: Int)
    case failed(FileAction)
    case installing(String)
    case installed(URL)
    /// `hadOld` if an older one was to be replaced.
    case notInstalled(URL, name: String, AppInstaller.Problem, hadOld: Bool)
}

struct ShelfAlert: View {
    let news: ShelfNews
    let module: ShelfModule

    var body: some View {
        switch news {
        case .made(let name, let count, let action):
            EventRow(EventSymbol(action.symbolName), title: title(name, count), detail: Text("Ready in the File Dock"))
        case .copied(let name, let count):
            EventRow(EventSymbol("link"), title: Text("Path Copied"), detail: title(name, count))
        case .failed(let action):
            EventRow(
                EventSymbol("exclamationmark.triangle.fill", tint: .yellow),
                title: action == .compress ? Text("Couldn’t Compress") : Text("Couldn’t Convert"),
                detail: Text("The original is unchanged.")
            )
        case .installing(let name):
            EventRow(EventSymbol(FileAction.install.symbolName), title: Text(verbatim: name), detail: Text("Installing…")) {
                ProgressView().controlSize(.small)
            }
        case .installed(let app):
            EventRow(EventSymbol("checkmark.circle.fill", tint: .green), title: Text(verbatim: app.deletingPathExtension().lastPathComponent), detail: Text("Installed")) {
                Button("Open") {
                    module.answer()
                    NSWorkspace.shared.openApplication(at: app, configuration: .init())
                }
                .buttonStyle(.glassProminent)
            }
        case .notInstalled(let file, let name, .exists, _):
            EventRow(EventSymbol(FileAction.install.symbolName), title: Text("Replace \(name)?"), detail: Text("Old app goes to Trash")) {
                Button("Replace") { module.install(file, replaces: true) }.buttonStyle(.glassProminent)
            }
        case .notInstalled(let file, let name, .isOpen, _):
            EventRow(Self.warning, title: Text("Quit \(name) First"), detail: Text("It’s still open")) {
                Button("Try Again") { module.install(file) }.buttonStyle(.glass)
            }
        case .notInstalled(_, _, .notAllowed, _):
            EventRow(Self.warning, title: Text("Finder Isn’t Allowed"), detail: Text("Needed to install")) {
                Button("Settings…") {
                    module.answer()
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") { NSWorkspace.shared.open(url) }
                }
                .buttonStyle(.glass)
            }
        case .notInstalled(_, _, .noApp, _):
            EventRow(Self.warning, title: Text("No App Found"), detail: Text("It may have its own installer."))
        case .notInstalled(_, _, _, let hadOld):
            EventRow(Self.warning, title: Text("Couldn’t Install"), detail: hadOld ? Text("The old one may be in the Trash.") : Text("Try dragging it to Applications."))
        }
    }

    private static let warning = EventSymbol("exclamationmark.triangle.fill", tint: .yellow)

    private func title(_ name: String?, _ count: Int) -> Text {
        name.map { Text(verbatim: $0) } ?? Text("\(count) files")
    }
}
