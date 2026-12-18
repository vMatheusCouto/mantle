import MantleCore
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
        .clipShape(.rect(cornerRadius: cornerRadius, style: .continuous))
        .animation(Motion.content, value: artwork)
        .accessibilityHidden(true)
    }
}

struct PlayingIndicator: View {
    let isPlaying: Bool
    let tint: Color
    var height: CGFloat = 14

    var body: some View {
        WaveformView(isPlaying: isPlaying, tint: tint, height: height)
            .fixedSize()
            .accessibilityElement()
            .accessibilityLabel(isPlaying ? "Playing" : "Paused")
    }
}

/// Large artwork beside controls styled like the system Now Playing ones.
struct MediaPanel: View {
    let module: MediaModule

    var body: some View {
        if let state = module.state {
            HStack(spacing: 16) {
                Button { module.openPlayer() } label: {
                    ArtworkView(artwork: module.artwork, size: module.contentHeight, cornerRadius: NotchModel.cornerRadius - NotchModel.sideMargin)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open player")
                VStack(spacing: 0) {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(state.track.title).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                            Text(state.track.artist ?? state.track.album ?? "")
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                        }
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        PlayingIndicator(isPlaying: state.isPlaying, tint: module.tint, height: 13)
                    }
                    Spacer(minLength: 0)
                    if let duration = state.duration {
                        PlaybackBar(state: state, duration: duration) { module.send(.seek($0)) }
                    }
                    Spacer(minLength: 0)
                    HStack(spacing: 22) {
                        TransportButton("Previous", symbol: "backward.fill", size: 20) { module.send(.previous) }
                        TransportButton(
                            state.isPlaying ? "Pause" : "Play",
                            symbol: state.isPlaying ? "pause.fill" : "play.fill",
                            size: 30
                        ) { module.send(.toggle) }
                        TransportButton("Next", symbol: "forward.fill", size: 20) { module.send(.next) }
                    }
                }
            }
            .frame(height: module.contentHeight)
        } else {
            ContentUnavailableView("Nothing Playing", systemImage: "music.note")
        }
    }
}

private struct TransportButton: View {
    let title: LocalizedStringKey
    let symbol: String
    let size: CGFloat
    let action: () -> Void

    init(_ title: LocalizedStringKey, symbol: String, size: CGFloat, action: @escaping () -> Void) {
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
                .foregroundStyle(.white)
                .frame(width: 40, height: 32)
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
                Text(format(position))
                GeometryReader { proxy in
                    Rectangle()
                        .fill(.white.opacity(0.22))
                        .overlay(alignment: .leading) {
                            Rectangle().fill(.white.opacity(0.75)).frame(width: proxy.size.width * position / duration)
                        }
                        .clipShape(.capsule)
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
            .font(.system(size: 10, weight: .medium))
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
