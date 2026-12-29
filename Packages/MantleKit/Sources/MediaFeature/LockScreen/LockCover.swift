import SwiftUI

/// The cover as an object: it leans slowly, light passes over it, and it turns
/// around to show the next one.
struct LockCover: View {
    let artwork: CGImage?
    let isPlaying: Bool
    /// In the small block, where it lies flat.
    let isSmall: Bool
    let side: CGFloat
    @State private var shown: CGImage?
    @State private var turn: Double = 0
    /// From -1 to 1.
    @State private var sideways: Double = 0
    @State private var back: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Color(white: 0.16)
            .overlay {
                if let shown {
                    Image(decorative: shown, scale: 2).resizable().interpolation(.high).scaledToFill()
                } else {
                    Image(systemName: "music.note").font(.system(size: side * 0.3)).foregroundStyle(.white.opacity(0.4))
                }
            }
            .overlay { sheen }
            .frame(width: side, height: side)
            .clipShape(.rect(cornerRadius: isSmall ? 10 : 14, style: .continuous))
            .overlay {
                // The edge that catches the light.
                RoundedRectangle(cornerRadius: isSmall ? 10 : 14, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [.white.opacity(0.35), .white.opacity(0.04)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
            }
            .rotation3DEffect(.degrees(turn), axis: (0, 1, 0), perspective: 0.45)
            .rotation3DEffect(.degrees(sideways * 7), axis: (0, 1, 0), perspective: 0.5)
            .rotation3DEffect(.degrees(back * 3.5), axis: (1, 0, 0), perspective: 0.5)
            .shadow(color: .black.opacity(isSmall ? 0 : 0.45), radius: isSmall ? 4 : 34, x: sideways * -14, y: isSmall ? 2 : 20)
            // Leans in while the song plays.
            .scaleEffect(isPlaying || isSmall ? 1 : 0.88)
            .animation(.spring(duration: 0.6, bounce: 0.25), value: isPlaying)
            .onAppear {
                shown = artwork
                if !isSmall { lean() }
            }
            .onChange(of: isSmall) {
                guard isSmall else { return lean() }
                withAnimation(.spring(duration: 0.5, bounce: 0)) { (sideways, back) = (0, 0) }
            }
            .task(id: artwork.map(ObjectIdentifier.init)) { await change() }
            .accessibilityHidden(true)
    }

    /// Two rhythms that never line up, so it does not look like a loop.
    private func lean() {
        guard !reduceMotion else { return }
        func swing(_ value: Binding<Double>, _ duration: Double) {
            withAnimation(.easeInOut(duration: duration / 2)) { value.wrappedValue = -1 } completion: {
                guard value.wrappedValue == -1 else { return }
                withAnimation(.easeInOut(duration: duration).repeatForever(autoreverses: true)) { value.wrappedValue = 1 }
            }
        }
        swing($sideways, 9)
        swing($back, 6.5)
    }

    private var sheen: some View {
        LinearGradient(stops: [
            .init(color: .clear, location: 0.3), .init(color: .white.opacity(0.17), location: 0.5), .init(color: .clear, location: 0.7),
        ], startPoint: .topLeading, endPoint: .bottomTrailing)
        .frame(width: side * 2.4, height: side * 2.4)
        .offset(x: sideways * side * 0.55, y: back * side * 0.2)
        .blendMode(.plusLighter)
        .opacity(reduceMotion || isSmall ? 0 : 1)
    }

    private func change() async {
        guard shown !== artwork else { return }
        // A cover often comes a moment after its song.
        if artwork == nil {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
        }
        guard shown != nil, !reduceMotion else {
            withAnimation(.smooth(duration: 0.5)) { shown = artwork }
            return
        }
        withAnimation(.easeIn(duration: 0.32)) { turn = 90 }
        try? await Task.sleep(for: .seconds(0.32))
        // On its edge, where nobody sees the change.
        shown = artwork
        turn = -90
        withAnimation(.spring(duration: 0.8, bounce: 0.28)) { turn = 0 }
    }
}
