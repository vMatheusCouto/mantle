import SwiftUI

struct StatusIcon: View {
    let event: StatusEvent?

    var body: some View {
        switch event {
        case .pluggedIn:
            Image(systemName: "bolt.fill").foregroundStyle(.green).accessibilityLabel("Plugged in")
        case .unplugged:
            Image(systemName: "powerplug").accessibilityLabel("On battery")
        case .lowBattery:
            Image(systemName: "battery.25percent").foregroundStyle(.red).accessibilityLabel("Low battery")
        case .audioOutput(let name, let isHeadphones):
            Image(systemName: isHeadphones ? "headphones" : "hifispeaker.fill").accessibilityLabel(name)
        case nil:
            EmptyView()
        }
    }
}

struct StatusValue: View {
    let event: StatusEvent?

    var body: some View {
        switch event {
        case .pluggedIn(let level), .unplugged(let level), .lowBattery(let level):
            Text(Double(level) / 100, format: .percent.precision(.fractionLength(0))).monospacedDigit()
        case .audioOutput:
            Image(systemName: "checkmark").foregroundStyle(.green).accessibilityHidden(true)
        case nil:
            EmptyView()
        }
    }
}

struct StatusPanel: View {
    let battery: BatteryState?
    let audioOutput: String?

    var body: some View {
        HStack(spacing: 12) {
            if let battery {
                StatusTile(
                    title: battery.isCharging ? "Charging" : battery.isPluggedIn ? "Plugged In" : "Battery",
                    value: (Double(battery.level) / 100).formatted(.percent.precision(.fractionLength(0))),
                    symbol: battery.isPluggedIn ? "bolt.fill" : "battery.75percent"
                )
            }
            if let audioOutput {
                StatusTile(title: "Sound Output", value: audioOutput, symbol: "hifispeaker.fill")
            }
        }
        .frame(maxHeight: .infinity)
    }
}

private struct StatusTile: View {
    let title: LocalizedStringKey
    let value: String
    let symbol: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: symbol).font(.title3)
            Spacer(minLength: 0)
            Text(value).font(.headline).lineLimit(1)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: 92, alignment: .leading)
        .background(.white.opacity(0.1), in: .rect(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }
}
