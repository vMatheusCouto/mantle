import CoreAudio
import Foundation

/// Reports when apps start or stop using the microphone or playing sound.
/// Only call apps are followed, and only through Core Audio's own events.
@MainActor
final class AudioProcessMonitor {
    /// Core Audio posts nothing for the separate input and output flags. These
    /// change along with them.
    private static let events = [
        address(kAudioProcessPropertyIsRunning),
        address(kAudioProcessPropertyDevices, scope: kAudioObjectPropertyScopeInput),
        address(kAudioProcessPropertyDevices, scope: kAudioObjectPropertyScopeOutput),
    ]
    private static let system = AudioObjectID(kAudioObjectSystemObject)

    private var listener: AudioObjectPropertyListenerBlock?
    private var followed: [AudioObjectID: String] = [:]
    private let isFollowed: (String) -> Bool

    init(isFollowed: @escaping (String) -> Bool = { CallApp(process: $0) != nil }) { self.isFollowed = isFollowed }

    func start(onChange: @escaping @MainActor () -> Void) {
        guard listener == nil else { return }
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated {
                self?.follow()
                onChange()
            }
        }
        listener = block
        var address = Self.address(kAudioHardwarePropertyProcessObjectList)
        AudioObjectAddPropertyListenerBlock(Self.system, &address, .main, block)
        follow()
        onChange()
    }

    func stop() {
        guard let listener else { return }
        var address = Self.address(kAudioHardwarePropertyProcessObjectList)
        AudioObjectRemovePropertyListenerBlock(Self.system, &address, .main, listener)
        followed.keys.forEach { listen(to: $0, false) }
        followed = [:]
        self.listener = nil
    }

    var processes: [AudioProcess] {
        followed.map { id, bundleID in
            AudioProcess(
                bundleID: bundleID,
                usesMicrophone: Self.flag(id, kAudioProcessPropertyIsRunningInput),
                playsSound: Self.flag(id, kAudioProcessPropertyIsRunningOutput)
            )
        }
    }

    func isPlaying(_ process: pid_t) -> Bool {
        followed.keys.contains { id in
            var address = Self.address(kAudioProcessPropertyPID), pid: pid_t = 0
            var size = UInt32(MemoryLayout<pid_t>.size)
            return AudioObjectGetPropertyData(id, &address, 0, nil, &size, &pid) == noErr && pid == process
                && Self.flag(id, kAudioProcessPropertyIsRunningOutput)
        }
    }

    private func follow() {
        let ids = Set(Self.allProcesses())
        // Processes that ended took their listeners with them.
        followed = followed.filter { ids.contains($0.key) }
        for id in ids where followed[id] == nil {
            guard let bundleID = Self.bundleID(of: id), isFollowed(bundleID) else { continue }
            followed[id] = bundleID
            listen(to: id, true)
        }
    }

    private func listen(to id: AudioObjectID, _ isOn: Bool) {
        guard let listener else { return }
        for event in Self.events {
            var address = event
            if isOn {
                AudioObjectAddPropertyListenerBlock(id, &address, .main, listener)
            } else {
                AudioObjectRemovePropertyListenerBlock(id, &address, .main, listener)
            }
        }
    }

    private static func address(
        _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
    }

    private static func allProcesses() -> [AudioObjectID] {
        var address = address(kAudioHardwarePropertyProcessObjectList)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return Array(ids.prefix(Int(size) / MemoryLayout<AudioObjectID>.size))
    }

    private static func bundleID(of id: AudioObjectID) -> String? {
        var address = address(kAudioProcessPropertyBundleID)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }

    private static func flag(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> Bool {
        var address = address(selector)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr && value != 0
    }
}
