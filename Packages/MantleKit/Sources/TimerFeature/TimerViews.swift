import MantleDesign
import SwiftUI

extension Color {
    /// The indigo of Focus in macOS, light enough to read on black.
    static let timer = Color(red: 0.56, green: 0.56, blue: 1)
}

extension FocusSession? {
    var tint: Color { self?.isBreak == true ? .mint : .timer }
    var symbolName: String {
        guard let self else { return "timer" }
        return self.isBreak ? "cup.and.saucer.fill" : "target"
    }
}

struct TimerCompactIcon: View {
    let phase: Countdown.Phase
    let focus: FocusSession?

    var body: some View {
        Image(systemName: symbolName)
            .foregroundStyle(focus.tint)
            .contentTransition(.symbolEffect(.replace))
            .accessibilityLabel("Timer")
    }

    private var symbolName: String {
        switch phase {
        case .paused: "pause.fill"
        case .finished: "bell.fill"
        case .idle, .running: focus.symbolName
        }
    }
}

struct CountdownText: View {
    let phase: Countdown.Phase
    var tint = Color.timer

    var body: some View {
        Group {
            switch phase {
            case .idle:
                Text(verbatim: "0:00")
            case .running(let end):
                Text(timerInterval: min(.now, end)...end, countsDown: true)
            case .paused(let remaining):
                Text(Duration.seconds(remaining), format: .time(pattern: remaining >= 3600 ? .hourMinuteSecond : .minuteSecond))
            case .finished:
                Text("Done")
            }
        }
        .monospacedDigit()
        .lineLimit(1)
        .foregroundStyle(tint)
    }
}

struct TimerAlert: View {
    let news: TimerModule.News
    let module: TimerModule

    var body: some View {
        switch news {
        case .done(let duration):
            EventRow(
                EventSymbol("bell.fill", tint: .timer),
                title: Text("Time’s Up"),
                detail: Text(Duration.seconds(duration), format: .units(allowed: [.hours, .minutes, .seconds], width: .abbreviated))
            ) {
                HStack(spacing: 8) {
                    Button("Repeat", systemImage: "arrow.clockwise") { module.repeatTimer() }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.glass)
                        .buttonBorderShape(.circle)
                    Button("Done") { module.reset() }.buttonStyle(.glassProminent).tint(.timer)
                }
            }
        case .rest(let minutes):
            EventRow(EventSymbol("cup.and.saucer.fill", tint: .mint), title: Text("Time for a Break"), detail: Text("\(minutes) minutes")) {
                Button("Skip") { module.skipPeriod() }.buttonStyle(.glass)
            }
        case .focus(let round):
            EventRow(EventSymbol("target", tint: .timer), title: Text("Back to Focus?"), detail: Text("Round \(round) of \(FocusSession.rounds)")) {
                Button("Start") { module.startPeriod() }.buttonStyle(.glassProminent).tint(.timer)
            }
        }
    }
}

struct TimerPanel: View {
    let module: TimerModule
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if module.typed != nil {
                TimeField(module: module).transition(.notchSwap(reduceMotion: reduceMotion))
            } else if module.countdown.phase == .idle {
                TimerChoices(module: module).transition(.notchSwap(reduceMotion: reduceMotion))
            } else {
                RunningTimer(module: module).transition(.notchSwap(reduceMotion: reduceMotion))
            }
        }
        .animation(Motion.resolved(Motion.content, reduceMotion: reduceMotion), value: module.typed != nil)
        .animation(Motion.resolved(Motion.content, reduceMotion: reduceMotion), value: module.countdown.phase == .idle)
    }
}

private struct TimerChoices: View {
    let module: TimerModule
    private let presets = [5, 10, 25]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(presets, id: \.self) { minutes in
                tile { module.begin(minutes: minutes) } top: {
                    Text(minutes, format: .number).font(.system(size: 30, weight: .semibold, design: .rounded))
                } label: {
                    Text("min")
                }
                .accessibilityLabel("Start \(minutes) minute timer")
            }
            tile { module.beginTyping() } top: {
                Image(systemName: "keyboard").font(.system(size: 22, weight: .medium))
            } label: {
                Text("Other")
            }
            .accessibilityLabel("Type a time")
            tile { module.beginFocus() } top: {
                Image(systemName: "target").font(.system(size: 24, weight: .medium)).foregroundStyle(Color.timer)
            } label: {
                Text("Focus")
            }
            .accessibilityLabel("Start focusing")
        }
    }

    private func tile(action: @escaping () -> Void, @ViewBuilder top: () -> some View, @ViewBuilder label: () -> some View) -> some View {
        Button(action: action) {
            VStack(spacing: 0) {
                top().frame(height: 36)
                label().font(PanelStyle.detail).foregroundStyle(.secondary)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: PanelStyle.tileSize)
            .tileGlass(interactive: true)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

/// Shows a time as it is typed. The keys arrive from the notch, which has no
/// field that could take them.
private struct TimeField: View {
    let module: TimerModule
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let typed = module.typed ?? "", duration = module.typedDuration
        HStack(spacing: PanelStyle.spacing) {
            SymbolTile("timer", tint: .timer)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 2) {
                    if !typed.isEmpty { Text(verbatim: typed) }
                    caret
                    if typed.isEmpty { Text(verbatim: "25m").foregroundStyle(.tertiary) }
                }
                .font(.system(size: 30, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)
                .lineLimit(1)
                Group {
                    if let duration {
                        Text(Duration.seconds(duration), format: .units(allowed: [.hours, .minutes, .seconds], width: .wide))
                    } else {
                        Text("Such as 25m, 1h30 or 90s")
                    }
                }
                .font(PanelStyle.detail)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                Spacer(minLength: 0)
                HStack(spacing: 8) {
                    Button("Start") { module.startTyped() }
                        .buttonStyle(.glassProminent).tint(.timer)
                        .disabled(duration == nil)
                    Button("Cancel") { module.endTyping() }.buttonStyle(.glass)
                }
                .buttonBorderShape(.capsule)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: PanelStyle.tileSize)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Type a time")
        .accessibilityValue(typed)
    }

    private var caret: some View {
        TimelineView(.periodic(from: .now, by: 0.55)) { context in
            let isOn = reduceMotion || Int(context.date.timeIntervalSinceReferenceDate / 0.55).isMultiple(of: 2)
            Capsule().fill(Color.timer).frame(width: 2.5, height: 28)
                .opacity(isOn ? 1 : 0)
                .animation(.smooth(duration: 0.2), value: isOn)
        }
        .accessibilityHidden(true)
    }
}

private struct RunningTimer: View {
    let module: TimerModule

    var body: some View {
        let isFinished = module.countdown.phase == .finished, focus = module.focus
        HStack(spacing: PanelStyle.spacing) {
            SymbolTile(isFinished && focus == nil ? "bell.fill" : focus.symbolName, tint: focus.tint)
            VStack(spacing: 0) {
                HStack {
                    heading
                    CountdownText(phase: module.countdown.phase, tint: focus.tint)
                        .font(.system(size: 28, weight: .semibold, design: .rounded))
                        .fixedSize()
                        .opacity(isFinished && focus != nil ? 0 : 1)
                }
                Spacer(minLength: 0)
                TimelineView(.animation(minimumInterval: 0.5, paused: !isRunning)) { context in
                    SlimBar(fraction: isFinished && focus != nil ? 0 : module.countdown.progress(at: context.date), tint: focus.tint)
                }
                .accessibilityHidden(true)
                Spacer(minLength: 0)
                HStack(spacing: 22) {
                    if !isFinished || focus != nil {
                        GlyphButton(isRunning ? "Pause" : isFinished ? "Start" : "Resume", symbol: isRunning ? "pause.fill" : "play.fill", size: 30) {
                            module.togglePause()
                        }
                    }
                    if focus != nil, !isFinished {
                        GlyphButton("Skip", symbol: "forward.end.fill", size: 22) { module.skipPeriod() }
                    }
                    GlyphButton("Stop", symbol: "xmark", size: 22) { module.reset() }
                }
            }
        }
        .frame(height: PanelStyle.tileSize)
    }

    private var heading: some View {
        if let focus = module.focus {
            PanelHeading(
                focus.isLongBreak ? Text("Long Break") : focus.isBreak ? Text("Break") : Text("Focus"),
                detail: Text("Round \(focus.round) of \(FocusSession.rounds)")
            )
        } else {
            PanelHeading(
                Text("Timer"),
                detail: Text(Duration.seconds(module.countdown.duration), format: .units(allowed: [.hours, .minutes, .seconds], width: .abbreviated))
            )
        }
    }

    private var isRunning: Bool {
        if case .running = module.countdown.phase { true } else { false }
    }
}
