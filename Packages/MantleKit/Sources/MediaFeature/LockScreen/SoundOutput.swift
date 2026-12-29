import CoreAudio
import Foundation

/// The delay between the Mac playing a sound and the user hearing it. Close
/// to nothing for speakers, and easily felt over Bluetooth.
enum SoundOutput {
    static var delay: TimeInterval {
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard let device: AudioObjectID = value(of: system, kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal, 0),
              let rate: Float64 = value(of: device, kAudioDevicePropertyNominalSampleRate, kAudioObjectPropertyScopeGlobal, 0), rate > 0 else { return 0 }
        let frames = [kAudioDevicePropertyLatency, kAudioDevicePropertySafetyOffset, kAudioDevicePropertyBufferFrameSize]
            .reduce(0.0) { $0 + Double(value(of: device, $1, kAudioObjectPropertyScopeOutput, UInt32(0)) ?? 0) }
        return min(frames / rate, 1)
    }

    static func value<Value>(of object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope, _ initial: Value) -> Value? {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        var value = initial, size = UInt32(MemoryLayout<Value>.size)
        let status = withUnsafeMutablePointer(to: &value) { AudioObjectGetPropertyData(object, &address, 0, nil, &size, $0) }
        return status == noErr ? value : nil
    }
}
