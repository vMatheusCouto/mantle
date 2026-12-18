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
        case .audioOutput(let name):
            Image(systemName: "hifispeaker.fill").accessibilityLabel(name)
        case .connected(let accessory):
            Image(systemName: accessory.symbolName).accessibilityLabel(accessory.name)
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
        case .audioOutput, .connected:
            Image(systemName: "checkmark").foregroundStyle(.green).accessibilityHidden(true)
        case nil:
            EmptyView()
        }
    }
}

/// Announces an accessory the way the system shows one nearby.
struct AccessoryAlert: View {
    let accessory: Accessory

    var body: some View {
        HStack(spacing: 12) {
            AccessoryModelView(symbolName: accessory.symbolName).frame(width: 84, height: 76)
            PanelHeading(Text(verbatim: accessory.name), detail: Text("Connected"))
            if let battery = accessory.battery {
                Gauge(value: Double(battery), in: 0...100) {
                    Text("Battery")
                } currentValueLabel: {
                    Text(battery, format: .number)
                }
                .gaugeStyle(.accessoryCircularCapacity)
                .tint(battery > 20 ? .green : .red)
                .scaleEffect(0.62)
                .frame(width: 40, height: 40)
            }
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
