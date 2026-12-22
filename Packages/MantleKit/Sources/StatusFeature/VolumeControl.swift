import AudioToolbox
import CoreAudio

/// Reads, changes and follows the volume of the current sound output.
@MainActor
final class VolumeControl {
    private static let system = AudioObjectID(kAudioObjectSystemObject)
    private static let volume = AudioOutputMonitor.address(
        kAudioHardwareServiceDeviceProperty_VirtualMainVolume, scope: kAudioDevicePropertyScopeOutput
    )
    private static let mute = AudioOutputMonitor.address(kAudioDevicePropertyMute, scope: kAudioDevicePropertyScopeOutput)
    private static let output = AudioOutputMonitor.address(kAudioHardwarePropertyDefaultOutputDevice)

    private var device: AudioDeviceID?
    private var last: Level?
    private var outputListener: AudioObjectPropertyListenerBlock?
    private var levelListener: AudioObjectPropertyListenerBlock?
    /// Devices set their own volume as they connect.
    private var settled = ContinuousClock.now

    func start(onChange: @escaping @MainActor (Level) -> Void) {
        guard outputListener == nil else { return }
        let level: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated {
                // Volume and mute are reported separately, often twice.
                guard let self, let new = self.current, new != self.last else { return }
                self.last = new
                if ContinuousClock.now >= self.settled { onChange(new) }
            }
        }
        let output: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated {
                self?.settled = .now + .seconds(1)
                self?.followOutput()
            }
        }
        levelListener = level
        outputListener = output
        var address = Self.output
        AudioObjectAddPropertyListenerBlock(Self.system, &address, .main, output)
        followOutput()
    }

    func stop() {
        guard let outputListener else { return }
        var address = Self.output
        AudioObjectRemovePropertyListenerBlock(Self.system, &address, .main, outputListener)
        unfollow()
        self.outputListener = nil
        levelListener = nil
        last = nil
    }

    /// Nil when the output has no volume of its own, like many displays.
    var current: Level? {
        guard let device, let value: Float32 = AudioOutputMonitor.read(device, Self.volume, default: 0) else { return nil }
        let isMuted: UInt32 = AudioOutputMonitor.read(device, Self.mute, default: 0) ?? 0
        return Level(kind: .volume, value: Double(value), isMuted: isMuted != 0)
    }

    /// - Returns: False when the output does not allow it.
    func set(_ level: Level) -> Bool {
        guard let device, let current else { return false }
        if current.value != level.value, !write(Float32(level.value), to: device, Self.volume) { return false }
        if current.isMuted != level.isMuted, !write(UInt32(level.isMuted ? 1 : 0), to: device, Self.mute) { return false }
        return true
    }

    private func write<Value: BitwiseCopyable>(_ value: Value, to device: AudioDeviceID, _ address: AudioObjectPropertyAddress) -> Bool {
        var address = address, value = value
        var isSettable: DarwinBoolean = false
        guard AudioObjectIsPropertySettable(device, &address, &isSettable) == noErr, isSettable.boolValue else { return false }
        return AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<Value>.size), &value) == noErr
    }

    private func followOutput() {
        unfollow()
        guard let levelListener,
              let id: AudioDeviceID = AudioOutputMonitor.read(Self.system, Self.output, default: 0),
              id != kAudioObjectUnknown else { return }
        device = id
        for var address in [Self.volume, Self.mute] {
            AudioObjectAddPropertyListenerBlock(id, &address, .main, levelListener)
        }
        last = current
    }

    private func unfollow() {
        guard let device, let levelListener else { return }
        for var address in [Self.volume, Self.mute] {
            AudioObjectRemovePropertyListenerBlock(device, &address, .main, levelListener)
        }
        self.device = nil
    }
}
