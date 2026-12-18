import MantleDesign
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
        HStack(spacing: 8) {
            if let battery {
                StatusTile(
                    title: battery.isCharging ? "Charging" : battery.isPluggedIn ? "Plugged In" : "Battery",
                    value: (Double(battery.level) / 100).formatted(.percent.precision(.fractionLength(0))),
                    symbol: battery.symbolName
                )
            }
            if let audioOutput {
                StatusTile(title: "Sound Output", value: audioOutput, symbol: "hifispeaker.fill")
            }
        }
    }
}

private struct StatusTile: View {
    let title: LocalizedStringKey
    let value: String
    let symbol: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: symbol).font(.system(size: 20, weight: .medium)).foregroundStyle(.white)
                .accessibilityHidden(true)
            Spacer(minLength: 0)
            PanelHeading(Text(value), detail: Text(title))
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: PanelStyle.tileSize, maxHeight: PanelStyle.tileSize)
        .tileGlass()
        .accessibilityElement(children: .combine)
    }
}
