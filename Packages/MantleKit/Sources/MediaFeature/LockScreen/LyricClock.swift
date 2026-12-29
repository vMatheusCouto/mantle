import SwiftUI

/// Tells which line is sung. Looks at the position itself again and again, as
/// the schedules of SwiftUI can leave out a change, and the line would stay.
struct LyricClock<Content: View>: View {
    let lyrics: Lyrics
    let state: MediaState
    @ViewBuilder let content: (Int?) -> Content
    @State private var shown: Int??

    /// Starts to move a little early, to arrive with the voice.
    static var lead: TimeInterval { 0.3 }

    private struct Song: Equatable {
        let lyrics: Lyrics
        let state: MediaState
    }

    private func active(at date: Date) -> Int? { lyrics.index(at: state.position(at: date) + Self.lead) }

    var body: some View {
        content(shown ?? active(at: .now))
            .task(id: Song(lyrics: lyrics, state: state)) {
                while !Task.isCancelled {
                    let now = Date.now, active = active(at: now)
                    if shown != .some(active) { shown = .some(active) }
                    guard state.isPlaying else { return }
                    let next = (active ?? -1) + 1
                    let left = lyrics.lines.indices.contains(next) ? (lyrics.lines[next].time - state.position(at: now) - Self.lead) / max(state.rate, 0.1) : 0.2
                    try? await Task.sleep(for: .seconds(min(max(left, 0.005), 0.2)), tolerance: .milliseconds(4))
                }
            }
    }
}
