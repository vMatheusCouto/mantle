import MantleDesign
import SwiftUI

enum ShelfNews: Sendable, Equatable {
    /// The name is nil for several files.
    case made(String?, count: Int, FileAction)
    case copied(String?, count: Int)
    case failed(FileAction)
}

struct ShelfAlert: View {
    let news: ShelfNews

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
        }
    }

    private func title(_ name: String?, _ count: Int) -> Text {
        name.map { Text(verbatim: $0) } ?? Text("\(count) files")
    }
}
