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

struct TimerPanel: View {
    let module: TimerModule
    private let presets = [1, 5, 10, 25]

    var body: some View {
        switch module.countdown.phase {
        case .idle:
            HStack(spacing: 12) {
                ForEach(presets, id: \.self) { minutes in
                    Button { module.begin(minutes: minutes) } label: {
                        VStack(spacing: 2) {
                            Text(minutes, format: .number).font(.title2.weight(.semibold))
                            Text("min").font(.caption).foregroundStyle(.secondary)
                        }
                        .frame(width: 64, height: 64)
                        .background(.white.opacity(0.1), in: .circle)
                        .contentShape(.circle)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Start \(minutes) minute timer")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .running, .paused, .finished:
            HStack {
                CountdownText(phase: module.countdown.phase)
                    .font(.system(size: 44, weight: .medium, design: .rounded))
                Spacer()
                if module.countdown.phase != .finished {
                    RoundButton(isPaused ? "Resume" : "Pause", symbol: isPaused ? "play.fill" : "pause.fill") {
                        module.togglePause()
                    }
                }
                RoundButton("Stop", symbol: "xmark") { module.reset() }
            }
            .frame(maxHeight: .infinity)
        }
    }

    private var isPaused: Bool {
        if case .paused = module.countdown.phase { true } else { false }
    }
}
