import AppKit

extension MediaModule {
    /// Looks like music playing, to show the notch at work. Never started, so
    /// it reads and controls nothing.
    public static func sample() -> MediaModule {
        let module = MediaModule(helper: .init(script: URL(filePath: "/"), library: URL(filePath: "/")))
        let cover = NSImage(size: NSSize(width: 160, height: 160), flipped: false) { bounds in
            NSGradient(colors: [.systemPink, .systemOrange, .systemYellow])?.draw(in: bounds, angle: 60)
            NSColor.white.withAlphaComponent(0.9).setFill()
            NSBezierPath(ovalIn: NSRect(x: 46, y: 46, width: 68, height: 68)).fill()
            return true
        }
        module.receive(MediaUpdate(players: [MediaMessage(
            title: String(localized: "Your Music"),
            artist: String(localized: "From any app"),
            isPlaying: true,
            duration: 214,
            elapsed: 72,
            artwork: cover.tiffRepresentation
        )]))
        return module
    }
}
