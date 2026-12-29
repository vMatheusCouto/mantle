import AppKit
import MantleDesign
import SwiftUI

struct ArtworkView: View {
    let artwork: CGImage?
    /// Stands in for media without a cover.
    var icon: NSImage?
    let size: CGFloat

    var body: some View {
        GeometryReader { proxy in
            // Corners follow the side, so they keep their look while artwork
            // travels between the compact and expanded notch.
            let radius = proxy.size.width * PanelStyle.tileRadius / PanelStyle.tileSize
            Color.white.opacity(artwork == nil && size > 30 ? 0.12 : 0)
                .overlay {
                    if let artwork {
                        Image(decorative: artwork, scale: 2).resizable().scaledToFill()
                    } else if let icon {
                        // Beside the closed notch it needs all the room there is.
                        Image(nsImage: icon).resizable().scaledToFit().padding(size > 30 ? proxy.size.width * 0.17 : 0)
                    } else {
                        Image(systemName: "music.note").font(.system(size: size * 0.45)).foregroundStyle(.secondary)
                    }
                }
                .clipShape(.rect(cornerRadius: radius, style: .continuous))
        }
            .notchShared("artwork")
            .frame(width: size, height: size)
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
            .notchShared("waveform", properties: .position)
            .accessibilityElement()
            .accessibilityLabel(isPlaying ? "Playing" : "Paused")
    }
}

/// Switches between players. Each circle shows what one of them plays.
struct PlayerPicker: View {
    let module: MediaModule
    @State private var isPointerNear = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    static let size: CGFloat = 36
    /// How close the pointer has to come before they light up.
    private static let reach: CGFloat = 14
    private var isLit: Bool { isPointerNear || contrast == .increased }

    var body: some View {
        let choices = module.choices
        let focusedID = module.focused?.id
        VStack(spacing: 6) {
            ForEach(choices) { player in
                Button { module.choose(player.id) } label: { circle(player, isSelected: player.id == focusedID) }
                    .buttonStyle(.plain)
                    .help(Text(verbatim: [player.state.track.title, player.name].compactMap(\.self).joined(separator: " – ")))
                    .accessibilityLabel(Text(verbatim: [player.name, player.state.track.title].compactMap(\.self).joined(separator: ", ")))
                    .accessibilityValue(player.state.isPlaying ? "Playing" : "Paused")
                    .accessibilityAddTraits(player.id == focusedID ? .isSelected : [])
                    .transition(.scale(scale: reduceMotion ? 1 : 0.8).combined(with: .opacity))
            }
        }
        .animation(Motion.resolved(Motion.compact, reduceMotion: reduceMotion), value: choices.map(\.id))
        .animation(.smooth(duration: 0.2), value: focusedID)
        .padding(Self.reach)
        .contentShape(.rect)
        .onHover { isPointerNear = $0 }
        .padding(-Self.reach)
        .animation(.smooth(duration: isPointerNear ? 0.2 : 0.4), value: isPointerNear)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Players")
    }

    private func circle(_ player: MediaPlayer, isSelected: Bool) -> some View {
        Color.white.opacity(0.12)
            .overlay {
                if let artwork = player.artwork {
                    Image(decorative: artwork, scale: 2).resizable().scaledToFill()
                } else if let icon = player.icon {
                    Image(nsImage: icon).resizable().scaledToFit().padding(3)
                } else {
                    Image(systemName: "music.note").font(.system(size: 12, weight: .medium)).foregroundStyle(.white)
                }
            }
            .clipShape(.circle)
            .opacity(isSelected ? 1 : 0.6)
            .padding(4)
            .frame(width: Self.size, height: Self.size)
            .background { Circle().fill(.white.opacity(isSelected ? 0.4 : 0)) }
            .glassEffect(.clear.tint(.black.opacity(0.12)).interactive(), in: .circle)
            // Changes a layer on top, as redrawing the glass takes longer than a frame.
            .overlay { Circle().fill(.black.opacity(isLit ? 0 : 0.55)).allowsHitTesting(false) }
            .overlay(alignment: .bottomTrailing) {
                // Already in the middle if there is no cover.
                if player.artwork != nil, let icon = player.icon {
                    Image(nsImage: icon).resizable().frame(width: 16, height: 16).offset(x: 2, y: 2)
                        .opacity(isLit ? 1 : 0.45)
                }
            }
            .contentShape(.circle.inset(by: -3))
    }
}

/// Large artwork beside controls styled like the system Now Playing ones.
struct MediaPanel: View {
    let module: MediaModule

    var body: some View {
        if let state = module.state {
            HStack(spacing: PanelStyle.spacing) {
                Button { module.openPlayer() } label: {
                    ArtworkView(artwork: module.artwork, icon: module.focused?.icon, size: PanelStyle.tileSize)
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
                            .allowsHitTesting(module.canControl)
                    }
                    Spacer(minLength: 0)
                    if module.canControl { controls(state) } else { openButton }
                }
            }
            .frame(height: PanelStyle.tileSize)
            .turning(module.turn)
        } else {
            PanelMessage("Nothing Playing", symbol: "music.note", detail: "Play something to control it here.")
        }
    }

    private func controls(_ state: MediaState) -> some View {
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

    /// macOS only lets the current player be controlled, so others open instead.
    private var openButton: some View {
        Button { module.openPlayer() } label: {
            if let name = module.focused?.name { Text("Open \(name)") } else { Text("Open Player") }
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.capsule)
        .frame(height: 32)
    }
}

/// Players correct their position by a moment when they start or stop. The time
/// waits instead of ticking back, and stands still while nothing plays.
@MainActor
final class SteadyPosition {
    private var last: TimeInterval?

    func next(_ position: TimeInterval, isPlaying: Bool) -> TimeInterval {
        if let last, isPlaying ? position < last && last - position < 1 : abs(position - last) < 1 { return last }
        last = position
        return position
    }
}

struct PlaybackBar: View {
    let state: MediaState
    let duration: TimeInterval
    let onSeek: (TimeInterval) -> Void
    @State private var dragged: TimeInterval?
    @State private var steady = SteadyPosition()

    var body: some View {
        // Only exists while the panel is open, and stops ticking when paused.
        TimelineView(.animation(minimumInterval: 0.5, paused: !state.isPlaying)) { context in
            let position = steady.next(dragged ?? state.position(at: context.date), isPlaying: state.isPlaying || dragged != nil)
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

/// The sound wave, or for a moment the way a swipe went.
struct SkipIndicator: View {
    let isPlaying: Bool
    let tint: Color
    let forward: Bool?
    @State private var last = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isSkipping = forward != nil
        PlayingIndicator(isPlaying: isPlaying, tint: tint)
            .opacity(isSkipping ? 0 : 1)
            .scaleEffect(isSkipping && !reduceMotion ? 0.8 : 1)
            .overlay {
                Image(systemName: forward ?? last ? "forward.fill" : "backward.fill")
                    .foregroundStyle(tint)
                    .fixedSize()
                    .opacity(isSkipping ? 1 : 0)
                    .offset(x: isSkipping || reduceMotion ? 0 : last ? -8 : 8)
                    .accessibilityHidden(true)
            }
            .animation(Motion.resolved(Motion.compact, reduceMotion: reduceMotion), value: isSkipping)
            .onChange(of: forward) { if let forward { last = forward } }
    }
}
