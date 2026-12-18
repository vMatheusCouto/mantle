import MantleDesign
import SwiftUI

struct ArtworkView: View {
    let artwork: CGImage?
    let size: CGFloat
    let cornerRadius: CGFloat

    var body: some View {
        ZStack {
            if let artwork {
                Image(decorative: artwork, scale: 2).resizable().scaledToFill()
            } else {
                Rectangle().fill(.white.opacity(0.12))
                Image(systemName: "music.note").font(.system(size: size * 0.45)).foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(.rect(cornerRadius: cornerRadius))
        .animation(Motion.content, value: artwork)
        .accessibilityHidden(true)
    }
}

struct PlayingIndicator: View {
    let isPlaying: Bool

    var body: some View {
        Image(systemName: "waveform")
            .symbolEffect(.variableColor.iterative, options: .repeating, isActive: isPlaying)
            .accessibilityLabel(isPlaying ? "Playing" : "Paused")
    }
}

struct MediaPanel: View {
    let module: MediaModule

    var body: some View {
        if let state = module.state {
            HStack(spacing: 16) {
                Button { module.openPlayer() } label: {
                    ArtworkView(artwork: module.artwork, size: 100, cornerRadius: 12)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Open player")
                VStack(alignment: .leading, spacing: 6) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(state.track.title).font(.headline)
                        Text(state.track.artist ?? state.track.album ?? "").font(.callout).foregroundStyle(.secondary)
                    }
                    .lineLimit(1)
                    if let duration = state.duration {
                        PlaybackBar(state: state, duration: duration) { module.send(.seek($0)) }
                    }
                    GlassEffectContainer(spacing: 8) {
                        HStack(spacing: 12) {
                            RoundButton("Previous", symbol: "backward.fill", size: .large) { module.send(.previous) }
                            RoundButton(
                                state.isPlaying ? "Pause" : "Play",
                                symbol: state.isPlaying ? "pause.fill" : "play.fill"
                            ) { module.send(.toggle) }
                            RoundButton("Next", symbol: "forward.fill", size: .large) { module.send(.next) }
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(maxHeight: .infinity)
        } else {
            ContentUnavailableView("Nothing Playing", systemImage: "music.note")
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
                time(position)
                Slider(
                    value: Binding { min(position, duration) } set: { dragged = $0 },
                    in: 0...duration
                ) {
                    Text("Playback position")
                } onEditingChanged: { isEditing in
                    guard !isEditing, let target = dragged else { return }
                    onSeek(target)
                    dragged = nil
                }
                .labelsHidden()
                .controlSize(.mini)
                .tint(.white)
                .accessibilityValue(Text(Duration.seconds(position), format: .time(pattern: .minuteSecond)))
                time(duration)
            }
        }
    }

    private func time(_ value: TimeInterval) -> some View {
        Text(Duration.seconds(value), format: .time(pattern: duration >= 3600 ? .hourMinuteSecond : .minuteSecond))
            .font(.caption2)
            .monospacedDigit()
            .foregroundStyle(.secondary)
    }
}
