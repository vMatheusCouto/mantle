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
                .buttonStyle(.plain)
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
                    HStack(spacing: 20) {
                        ControlButton("Previous", symbol: "backward.fill") { module.send(.previous) }
                        ControlButton(
                            state.isPlaying ? "Pause" : "Play",
                            symbol: state.isPlaying ? "pause.fill" : "play.fill",
                            size: 22
                        ) { module.send(.toggle) }
                        ControlButton("Next", symbol: "forward.fill") { module.send(.next) }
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

private struct ControlButton: View {
    let title: LocalizedStringKey
    let symbol: String
    let size: CGFloat
    let action: () -> Void

    init(_ title: LocalizedStringKey, symbol: String, size: CGFloat = 16, action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.size = size
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 32, height: 28)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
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
                GeometryReader { proxy in
                    Capsule()
                        .fill(.white.opacity(0.2))
                        .overlay(alignment: .leading) {
                            Rectangle().fill(.white).frame(width: proxy.size.width * position / duration)
                        }
                        .clipShape(.capsule)
                        .frame(height: dragged == nil ? 5 : 8)
                        .frame(maxHeight: .infinity)
                        .contentShape(.rect)
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { dragged = target($0.location.x, width: proxy.size.width) }
                                .onEnded {
                                    onSeek(target($0.location.x, width: proxy.size.width))
                                    dragged = nil
                                }
                        )
                }
                .frame(height: 12)
                time(duration)
            }
            .accessibilityElement()
            .accessibilityLabel("Playback position")
            .accessibilityValue(Text(Duration.seconds(position), format: .time(pattern: .minuteSecond)))
            .accessibilityAdjustableAction { direction in
                onSeek(min(duration, max(0, position + (direction == .increment ? 10 : -10))))
            }
        }
    }

    private func target(_ x: CGFloat, width: CGFloat) -> TimeInterval {
        width > 0 ? min(max(x / width, 0), 1) * duration : 0
    }

    private func time(_ value: TimeInterval) -> some View {
        Text(Duration.seconds(value), format: .time(pattern: duration >= 3600 ? .hourMinuteSecond : .minuteSecond))
            .font(.caption2)
            .monospacedDigit()
            .foregroundStyle(.secondary)
    }
}
