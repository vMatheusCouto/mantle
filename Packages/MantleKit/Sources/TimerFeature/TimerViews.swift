import MantleDesign
import SwiftUI

struct TimerCompactIcon: View {
    let phase: Countdown.Phase

    var body: some View {
        Image(systemName: symbolName)
            .foregroundStyle(.orange)
            .contentTransition(.symbolEffect(.replace))
            .accessibilityLabel("Timer")
    }

    private var symbolName: String {
        switch phase {
        case .paused: "pause.fill"
        case .finished: "bell.fill"
        case .idle, .running: "timer"
        }
    }
}

struct CountdownText: View {
    let phase: Countdown.Phase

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
        .foregroundStyle(.orange)
    }
}

struct TimerAlert: View {
    let duration: TimeInterval
    let module: TimerModule

    var body: some View {
        EventRow(
            EventSymbol("bell.fill", tint: .orange),
            title: Text("Time’s Up"),
            detail: Text(Duration.seconds(duration), format: .units(allowed: [.hours, .minutes, .seconds], width: .abbreviated))
        ) {
            HStack(spacing: 8) {
                Button("Repeat", systemImage: "arrow.clockwise") { module.repeatTimer() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                Button("Done") { module.reset() }.buttonStyle(.glassProminent).tint(.orange)
            }
        }
    }
}

struct TimerPanel: View {
    let module: TimerModule
    private let presets = [1, 5, 10, 25]

    var body: some View {
        if module.countdown.phase == .idle {
            HStack(spacing: 8) {
                ForEach(presets, id: \.self) { minutes in
                    Button { module.begin(minutes: minutes) } label: {
                        VStack(spacing: 0) {
                            Text(minutes, format: .number).font(.system(size: 30, weight: .semibold, design: .rounded))
                            Text("min").font(PanelStyle.detail).foregroundStyle(.secondary)
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: PanelStyle.tileSize)
                        .tileGlass(interactive: true)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Start \(minutes) minute timer")
                }
            }
        } else {
            let isFinished = module.countdown.phase == .finished
            HStack(spacing: PanelStyle.spacing) {
                SymbolTile(isFinished ? "bell.fill" : "timer", tint: .orange)
                VStack(spacing: 0) {
                    HStack {
                        PanelHeading(
                            Text("Timer"),
                            detail: Text(Duration.seconds(module.countdown.duration), format: .units(allowed: [.hours, .minutes], width: .abbreviated))
                        )
                        CountdownText(phase: module.countdown.phase)
                            .font(.system(size: 28, weight: .semibold, design: .rounded))
                            .fixedSize()
                    }
                    Spacer(minLength: 0)
                    TimelineView(.animation(minimumInterval: 0.5, paused: !isRunning)) { context in
                        SlimBar(fraction: module.countdown.progress(at: context.date), tint: .orange)
                    }
                    .accessibilityHidden(true)
                    Spacer(minLength: 0)
                    HStack(spacing: 22) {
                        if !isFinished {
                            GlyphButton(isRunning ? "Pause" : "Resume", symbol: isRunning ? "pause.fill" : "play.fill", size: 30) {
                                module.togglePause()
                            }
                        }
                        GlyphButton("Stop", symbol: "xmark", size: 22) { module.reset() }
                    }
                }
            }
            .frame(height: PanelStyle.tileSize)
        }
    }

    private var isRunning: Bool {
        if case .running = module.countdown.phase { true } else { false }
    }
}
