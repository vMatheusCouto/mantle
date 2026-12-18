import CoreAudio
import Foundation

/// Reports changes of the default audio output device.
@MainActor
final class AudioOutputMonitor {
    struct Device: Sendable, Equatable {
        let id: AudioDeviceID
        let name: String
        let isHeadphones: Bool
    }

    private var listener: AudioObjectPropertyListenerBlock?
    private static func address(
        _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    func start(onChange: @escaping @MainActor (Device) -> Void) {
        guard listener == nil else { return }
        var last = Self.current()
        let block: AudioObjectPropertyListenerBlock = { _, _ in
            MainActor.assumeIsolated {
                guard let device = Self.current(), device.id != last?.id else { return }
                last = device
                onChange(device)
            }
        }
        var address = Self.address(kAudioHardwarePropertyDefaultOutputDevice)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main, block)
        listener = block
    }

    func stop() {
        guard let listener else { return }
        var address = Self.address(kAudioHardwarePropertyDefaultOutputDevice)
        AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main, listener)
        self.listener = nil
    }

    static func current() -> Device? {
        guard let id: AudioDeviceID = read(AudioObjectID(kAudioObjectSystemObject), address(kAudioHardwarePropertyDefaultOutputDevice), default: 0),
              id != kAudioObjectUnknown else { return nil }
        let transport: UInt32 = read(id, address(kAudioDevicePropertyTransportType), default: 0) ?? 0
        let source: UInt32 = read(id, address(kAudioDevicePropertyDataSource, scope: kAudioDevicePropertyScopeOutput), default: 0) ?? 0
        let wiredHeadphones: UInt32 = 0x6864_706E // 'hdpn'
        return Device(
            id: id,
            name: name(of: id),
            isHeadphones: source == wiredHeadphones || (transport == kAudioDeviceTransportTypeBluetooth && !isSpeaker(id))
        )
    }

    /// Bluetooth speakers describe their output stream as one.
    private static func isSpeaker(_ id: AudioDeviceID) -> Bool {
        let streams = address(kAudioDevicePropertyStreams, scope: kAudioDevicePropertyScopeOutput)
        guard let stream: AudioStreamID = read(id, streams, default: 0), stream != 0 else { return false }
        let terminal: UInt32? = read(stream, address(kAudioStreamPropertyTerminalType), default: 0)
        return terminal == kAudioStreamTerminalTypeSpeaker
    }

    private static func name(of id: AudioDeviceID) -> String {
        let name: Unmanaged<CFString>?? = read(id, address(kAudioObjectPropertyName), default: nil)
        return (name ?? nil)?.takeRetainedValue() as String? ?? ""
    }

    private static func read<Value>(
        _ object: AudioObjectID,
        _ address: AudioObjectPropertyAddress,
        default initial: Value
    ) -> Value? {
        var address = address
        var value = initial
        var size = UInt32(MemoryLayout<Value>.size)
        let status = withUnsafeMutablePointer(to: &value) {
            AudioObjectGetPropertyData(object, &address, 0, nil, &size, $0)
        }
        return status == noErr ? value : nil
    }
}
