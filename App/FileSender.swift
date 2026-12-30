import AppKit
import MantleCore
import ShelfFeature

/// Hands files to AirDrop or Blip, which ask who receives them.
@MainActor
enum FileSender {
    /// Each service with the app it belongs to.
    private static let services: [(name: NSSharingService.Name, app: String)] = [
        (.sendViaAirDrop, "com.apple.finder.Open-AirDrop"),
        (.init("net.blip.macos.share"), "net.blip.macos"),
    ]
    /// A service must outlive the window it opens.
    private static var current: NSSharingService?

    /// Only apps that are installed and accept these files.
    static func destinations(for files: [URL], actions: [FileAction]) -> [FileDropModel.Destination] {
        func row(_ actions: [FileAction]) -> [FileDropModel.Destination] {
            actions.map { .init(id: $0.rawValue, title: $0.title, icon: nil, symbol: $0.symbolName) }
        }
        // What an app is most likely dragged here for.
        return row(actions.filter { $0 == .install }) + apps(for: files) + row(actions.filter { $0 != .install })
    }

    private static func apps(for files: [URL]) -> [FileDropModel.Destination] {
        services.compactMap { name, app in
            guard let service = NSSharingService(named: name), files.isEmpty || service.canPerform(withItems: files) else { return nil }
            // The icon of the app follows the icon style of the system. The one
            // of the service does not.
            let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app)
            let icon = url.map { NSWorkspace.shared.icon(forFile: $0.path) } ?? service.image
            return .init(id: name.rawValue, title: service.title, icon: scaled(icon))
        }
    }

    /// Drawn at the size it is shown, as scaling it on screen looks jagged.
    private static func scaled(_ icon: NSImage) -> CGImage? {
        let side = Int(FileDropModel.Destination.iconSide * 2)
        guard let context = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.interpolationQuality = .high
        // Icons can look different in dark mode, so all follow the system.
        NSApp.effectiveAppearance.performAsCurrentDrawingAppearance {
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
            icon.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
            NSGraphicsContext.restoreGraphicsState()
        }
        return context.makeImage()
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
