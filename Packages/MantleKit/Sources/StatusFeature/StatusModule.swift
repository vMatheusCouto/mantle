import IOKit.ps
import MantleCore
import Observation
import SwiftUI

/// Announces power and audio output changes for a few seconds.
@MainActor
@Observable
public final class StatusModule: NotchModule {
    public let id = "status"
    public let title: LocalizedStringResource = "Status"
    public let symbolName = "bolt.fill"
    static let displayTime: Duration = .seconds(4)

    private(set) var event: StatusEvent?
    private(set) var battery: BatteryState?
    private(set) var audioOutput: String?
    @ObservationIgnored private var powerSource: CFRunLoopSource?
    @ObservationIgnored private let audio = AudioOutputMonitor()
    @ObservationIgnored private var expiry: Task<Void, Never>?

    public init() {}

    public var compactPriority: ActivityPriority? {
        switch event {
        case nil: nil
        case .lowBattery: .critical
        default: .elevated
        }
    }

    public var compactLeading: some View { StatusIcon(event: event) }
    public var compactTrailing: some View { StatusValue(event: event) }
    public var expanded: some View { StatusPanel(battery: battery, audioOutput: audioOutput) }

    public func start() {
        guard powerSource == nil else { return }
        battery = .current()
        audioOutput = AudioOutputMonitor.current()?.name
        // The module outlives the source: stop() removes it before release.
        let context = Unmanaged.passUnretained(self).toOpaque()
        if let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let module = Unmanaged<StatusModule>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { module.powerChanged() }
        }, context)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
            powerSource = source
        }
        audio.start { [weak self] device in
            self?.audioOutput = device.name
            self?.announce(.audioOutput(name: device.name, isHeadphones: device.isHeadphones))
        }
    }

    public func stop() {
        if let powerSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), powerSource, .commonModes) }
        powerSource = nil
        audio.stop()
        expiry?.cancel()
        event = nil
    }

    private func powerChanged() {
        let new = BatteryState.current()
        guard new != battery else { return }
        if let old = battery, let new, let event = StatusEvent(from: old, to: new) { announce(event) }
        battery = new
    }

    func announce(_ event: StatusEvent) {
        self.event = event
        expiry?.cancel()
        expiry = Task { [weak self] in
            try? await Task.sleep(for: Self.displayTime)
            guard !Task.isCancelled else { return }
            self?.event = nil
        }
    }
}
