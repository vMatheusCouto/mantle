import Foundation

/// An app people make calls with, recognized by who uses the microphone.
struct CallApp: Sendable, Equatable {
    /// App whose name and icon stand for the call.
    let bundleID: String

    /// Helpers do the work in many apps, so these match by prefix.
    private static let known = [
        "net.whatsapp.WhatsApp", "com.hnc.Discord", "com.tinyspeck.slackmacgap", "us.zoom.xos",
        "com.microsoft.teams2", "ru.keepcoder.Telegram", "org.telegram.desktop", "org.whispersystems.signal-desktop",
        "com.google.Chrome", "com.microsoft.edgemac", "company.thebrowser.Browser", "com.brave.Browser", "org.mozilla.firefox",
    ]
    /// FaceTime and iPhone calls run in system processes.
    private static let system = ["com.apple.avconferenced", "com.apple.TelephonyUtilities"]

    init?(process: String) {
        if Self.system.contains(process) {
            bundleID = "com.apple.FaceTime"
        } else if let match = Self.known.first(where: { process == $0 || process.hasPrefix($0 + ".") }) {
            bundleID = match
        } else {
            return nil
        }
    }
}

struct AudioProcess: Sendable, Equatable {
    let bundleID: String
    let usesMicrophone: Bool
    let playsSound: Bool
}

enum CallDetector {
    /// A call starts once an app both listens and plays, which leaves out
    /// voice messages. It goes on while the app does either, because muting
    /// releases the microphone in some apps.
    static func app(in processes: [AudioProcess], current: CallApp?) -> CallApp? {
        var microphone: [String: Bool] = [:], sound: [String: Bool] = [:]
        var order: [CallApp] = []
        for process in processes {
            guard let app = CallApp(process: process.bundleID) else { continue }
            if !order.contains(app) { order.append(app) }
            microphone[app.bundleID, default: false] = microphone[app.bundleID, default: false] || process.usesMicrophone
            sound[app.bundleID, default: false] = sound[app.bundleID, default: false] || process.playsSound
        }
        func has(_ values: [String: Bool], _ app: CallApp) -> Bool { values[app.bundleID] ?? false }
        if let current, has(microphone, current) || has(sound, current) { return current }
        return order.first { has(microphone, $0) && has(sound, $0) }
    }
}
