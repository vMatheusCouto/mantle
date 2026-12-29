import MantleDesign
import SwiftUI

/// A small glass block above the password field while the lock screen itself
/// is shown. A click beside its buttons opens the large player. The cover is
/// laid over it by the player, as it comes from there.
struct LockBlock: View {
    let lock: LockScreen
    let state: MediaState

    nonisolated static let size = CGSize(width: 340, height: 68)
    nonisolated static let cover: CGFloat = 46

    var body: some View {
        let media = lock.media
        HStack(spacing: 14) {
            Button { lock.open() } label: {
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: state.track.title).font(.headline)
                    if let artist = state.track.artist ?? state.track.album {
                        Text(verbatim: artist).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .lineLimit(1)
                .padding(.leading, 11 + Self.cover + 11)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(lock.isAlone ? "Open Player" : "Show Lyrics")
            if media.canControl {
                HStack(spacing: 12) {
                    GlyphButton("Previous", symbol: "backward.fill", size: 15) { media.send(.previous) }
                    GlyphButton(state.isPlaying ? "Pause" : "Play", symbol: state.isPlaying ? "pause.fill" : "play.fill", size: 22) { media.send(.toggle) }
                    GlyphButton("Next", symbol: "forward.fill", size: 15) { media.send(.next) }
                }
            }
        }
        .padding(.trailing, 16)
        .frame(width: Self.size.width, height: Self.size.height)
        .glassEffect(.regular, in: .rect(cornerRadius: 22, style: .continuous))
    }
}
