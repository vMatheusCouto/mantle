import Foundation
import IOKit.ps

struct BatteryState: Sendable, Equatable {
    var level: Int
    var isPluggedIn: Bool
    var isCharging: Bool

    static func current() -> BatteryState? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in sources {
            guard let values = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  let state = BatteryState(description: values) else { continue }
            return state
        }
        return nil
    }
}

extension BatteryState {
    init?(description: [String: Any]) {
        guard description[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
              let capacity = description[kIOPSCurrentCapacityKey] as? Int,
              let maximum = description[kIOPSMaxCapacityKey] as? Int, maximum > 0 else { return nil }
        level = capacity * 100 / maximum
        isPluggedIn = description[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
        isCharging = description[kIOPSIsChargingKey] as? Bool ?? false
    }
}

extension BatteryState {
    var symbolName: String {
        if isPluggedIn { return "battery.100percent.bolt" }
        return switch level {
        case 88...: "battery.100percent"
        case 63..<88: "battery.75percent"
        case 38..<63: "battery.50percent"
        case 13..<38: "battery.25percent"
        default: "battery.0percent"
        }
    }
}

enum StatusEvent: Sendable, Equatable {
    case pluggedIn(level: Int)
    case unplugged(level: Int)
    case lowBattery(level: Int)
    case audioOutput(name: String)
    case connected(Accessory)

    static let lowLevels = [20, 10, 5]

    /// The change worth announcing between two readings, if any.
    init?(from old: BatteryState, to new: BatteryState) {
        if old.isPluggedIn != new.isPluggedIn {
            self = new.isPluggedIn ? .pluggedIn(level: new.level) : .unplugged(level: new.level)
        } else if !new.isPluggedIn, Self.lowLevels.contains(where: { old.level > $0 && new.level <= $0 }) {
            self = .lowBattery(level: new.level)
        } else {
            return nil
        }
    }
}
