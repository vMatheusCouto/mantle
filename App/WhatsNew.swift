import UpdateFeature

/// The main points of this version, shown after an update. Few and short, one
/// line each. The release script checks that they were written for the version.
enum WhatsNew {
    static let version = "2026.12.0-beta.5"
    static let points = [
        NewsPoint("Drop an app to install it", symbol: "arrow.down.app.fill"),
        NewsPoint("A blurred cover behind your music", symbol: "music.note"),
        NewsPoint("Paused videos stay in the notch", symbol: "pause.fill"),
        NewsPoint("A countdown to your next event", symbol: "calendar"),
        NewsPoint("Hovering opens what you see", symbol: "cursorarrow"),
    ]
}
