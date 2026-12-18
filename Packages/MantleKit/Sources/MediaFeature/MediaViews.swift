import MantleDesign
import SwiftUI

struct ArtworkView: View {
    let artwork: CGImage?
    let size: CGFloat

    var body: some View {
        Color.white.opacity(artwork == nil ? 0.12 : 0)
            .overlay {
                if let artwork {
                    Image(decorative: artwork, scale: 2).resizable().scaledToFill()
                } else {
                    Image(systemName: "music.note").font(.system(size: size * 0.45)).foregroundStyle(.secondary)
                }
            }
            .clipShape(ArtworkShape())
            .notchShared("artwork")
            .frame(width: size, height: size)
            .animation(Motion.content, value: artwork)
            .accessibilityHidden(true)
    }
}

/// Corners scale with the side, so they keep their look while artwork travels
/// between the compact and expanded notch.
private struct ArtworkShape: Shape {
    func path(in rect: CGRect) -> Path {
        let radius = min(rect.width, rect.height) * PanelStyle.tileRadius / PanelStyle.tileSize
        return Path(roundedRect: rect, cornerRadius: radius, style: .continuous)
    }
}

struct PlayingIndicator: View {
    let isPlaying: Bool
    let tint: Color
    var height: CGFloat = 14

    var body: some View {
        WaveformView(isPlaying: isPlaying, tint: tint, height: height)
            .fixedSize()
            .notchShared("waveform", properties: .position)
            .accessibilityElement()
            .accessibilityLabel(isPlaying ? "Playing" : "Paused")
    }
}

/// Large artwork beside controls styled like the system Now Playing ones.
struct MediaPanel: View {
    let module: MediaModule

    var body: some View {
        if let state = module.state {
            HStack(spacing: PanelStyle.spacing) {
                Button { module.openPlayer() } label: {
                    ArtworkView(artwork: module.artwork, size: PanelStyle.tileSize)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open player")
                VStack(spacing: 0) {
                    HStack(spacing: 10) {
                        PanelHeading(
                            Text(state.track.title),
                            detail: (state.track.artist ?? state.track.album).map { Text($0) }
                        )
                        PlayingIndicator(isPlaying: state.isPlaying, tint: module.tint, height: 13)
                    }
                    Spacer(minLength: 0)
                    if let duration = state.duration {
                        PlaybackBar(state: state, duration: duration) { module.send(.seek($0)) }
                    }
                    Spacer(minLength: 0)
                    HStack(spacing: 22) {
                        GlyphButton("Previous", symbol: "backward.fill", size: 20) { module.send(.previous) }
                        GlyphButton(
                            state.isPlaying ? "Pause" : "Play",
                            symbol: state.isPlaying ? "pause.fill" : "play.fill",
                            size: 30
                        ) { module.send(.toggle) }
                        GlyphButton("Next", symbol: "forward.fill", size: 20) { module.send(.next) }
                    }
                }
            }
            .frame(height: PanelStyle.tileSize)
        } else {
            PanelMessage("Nothing Playing", symbol: "music.note", detail: "Play something to control it here.")
        }
    }
}

private struct PlaybackBar: View {
    let state: MediaState
    let duration: TimeInterval
    let onSeek: (TimeInterval) -> Void
    @State private var dragged: TimeInterval?

    var body: some View {
        // Only exists while the panel is open, and stops ticking when paused.
        TimelineView(.animation(minimumInterval: 0.5, paused: !state.isPlaying)) { context in
            let position = dragged ?? state.position(at: context.date)
            HStack(spacing: 8) {
                Text(format(position))
                GeometryReader { proxy in
                    SlimBar(fraction: position / duration)
                        .contentShape(.rect.inset(by: -8))
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { dragged = target($0.location.x, width: proxy.size.width) }
                                .onEnded {
                                    onSeek(target($0.location.x, width: proxy.size.width))
                                    dragged = nil
                                }
                        )
                }
                .frame(height: 6)
                Text(verbatim: "\u{2212}" + format(max(0, duration - position)))
            }
            .font(PanelStyle.caption)
            .monospacedDigit()
            .foregroundStyle(.secondary)
            .accessibilityElement()
            .accessibilityLabel("Playback position")
            .accessibilityValue(format(position))
            .accessibilityAdjustableAction { direction in
                onSeek(min(duration, max(0, position + (direction == .increment ? 10 : -10))))
            }
        }
    }

    private func target(_ x: CGFloat, width: CGFloat) -> TimeInterval {
        width > 0 ? min(max(x / width, 0), 1) * duration : 0
    }

    private func format(_ value: TimeInterval) -> String {
        Duration.seconds(value.rounded(.down))
            .formatted(.time(pattern: duration >= 3600 ? .hourMinuteSecond : .minuteSecond))
    }
}
