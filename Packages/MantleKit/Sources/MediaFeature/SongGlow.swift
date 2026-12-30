import AppKit
import MantleCore
import SwiftUI

@MainActor
@Observable
final class SongGlow {
    private(set) var picture: CGImage?
    @ObservationIgnored private var cover: CGImage?
    @ObservationIgnored private var reading: Task<Void, Never>?

    /// Read as soon as the cover is there, so the notch opens already lit.
    func adopt(_ cover: CGImage?) {
        guard cover !== self.cover else { return }
        self.cover = cover
        reading?.cancel()
        // The last one stays until the next song has a cover.
        guard let cover else { return }
        reading = Task { [weak self] in
            guard let palette = await CoverPalette.read(cover), !Task.isCancelled, let self else { return }
            let picture = await GlowPicture.make(from: cover, palette: palette)
            guard !Task.isCancelled else { return }
            self.picture = picture
        }
    }
}

struct SongGlowView: View {
    let module: MediaModule
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isPlaying = module.state?.isPlaying ?? false
        GlowLayers(
            picture: module.songGlow.picture,
            isMoving: isPlaying && !reduceMotion
        )
        .offset(x: module.turn.offset * 0.35)
        .opacity(isPlaying ? 1 : 0.5)
        .animation(.smooth(duration: 0.7), value: isPlaying)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
