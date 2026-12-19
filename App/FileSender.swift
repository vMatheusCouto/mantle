import AppKit
import MantleCore

/// Hands files to AirDrop or Blip, which ask who receives them.
@MainActor
enum FileSender {
    private static let names = [NSSharingService.Name.sendViaAirDrop, .init("net.blip.macos.share")]
    /// A service must outlive the window it opens.
    private static var current: NSSharingService?

    /// Only apps that are installed and accept these files.
    static func destinations(for files: [URL]) -> [FileDropModel.Destination] {
        names.compactMap { name in
            guard let service = NSSharingService(named: name), files.isEmpty || service.canPerform(withItems: files) else { return nil }
            var rect = CGRect(x: 0, y: 0, width: 40, height: 40)
            return .init(id: name.rawValue, title: service.title, icon: service.image.cgImage(forProposedRect: &rect, context: nil, hints: nil))
        }
    }

    static func send(_ files: [URL], to destination: FileDropModel.Destination) {
        Task {
            // After the notch has closed.
            try? await Task.sleep(for: .milliseconds(350))
            NSApp.activate()
            current = NSSharingService(named: .init(destination.id))
            current?.perform(withItems: files)
        }
    }
}
