import AppKit
import CoreAudio
import os

/// Hears how loud one player is, from low to high notes. The sound is measured
/// as it passes and never kept, and no other app is heard.
@MainActor
final class SoundListener {
    private let meter = SoundMeter()
    private var tap = AudioObjectID(kAudioObjectUnknown)
    private var device = AudioObjectID(kAudioObjectUnknown)
    private var callback: AudioDeviceIOProcID?
    private let queue = DispatchQueue(label: "sound", qos: .userInteractive)
    private static let logger = Logger(subsystem: "io.github.vmatheuscouto.Mantle", category: "sound")

    var isRunning: Bool { callback != nil }
    /// Four levels from 0 to 1, low notes first, for the sound that is heard
    /// now rather than the one the Mac plays now. Nil if there is none.
    nonisolated func levels(delay: TimeInterval, earlier: TimeInterval = 0) -> SIMD4<Float>? {
        // The spring and drawing take a moment too, which the delay of the output makes up for.
        meter.levels(at: ProcessInfo.processInfo.systemUptime - max(delay - 0.09, 0) - earlier)
    }

    /// macOS asks for permission the first time.
    func start(bundle: String?, pid: Int32?) {
        guard !isRunning else { return }
        let sources = Self.sources(bundle: bundle, pid: pid)
        guard !sources.isEmpty else { return Self.logger.info("no sound from the player") }
        let description = CATapDescription(stereoMixdownOfProcesses: sources)
        description.uuid = UUID()
        description.isPrivate = true
        description.muteBehavior = .unmuted
        var status = AudioHardwareCreateProcessTap(description, &tap)
        guard status == noErr else { return fail("tap", status) }
        let settings: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Mantle Sound Wave",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: description.uuid.uuidString, kAudioSubTapDriftCompensationKey: true]],
        ]
        status = AudioHardwareCreateAggregateDevice(settings as CFDictionary, &device)
        guard status == noErr else { return fail("device", status) }
        let rate: Float64 = Self.value(of: tap, kAudioTapPropertyFormat, AudioStreamBasicDescription())?.mSampleRate ?? 48000
        meter.prepare(rate: rate)
        status = AudioDeviceCreateIOProcIDWithBlock(&callback, device, queue, Self.reader(meter))
        guard status == noErr, let callback else { return fail("reader", status) }
        status = AudioDeviceStart(device, callback)
        guard status == noErr else { return fail("start", status) }
        Self.logger.info("listening to \(sources.count) sources at \(rate)")
    }

    func stop() {
        if let callback {
            AudioDeviceStop(device, callback)
            AudioDeviceDestroyIOProcID(device, callback)
        }
        callback = nil
        if device != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(device) }
        if tap != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tap) }
        device = AudioObjectID(kAudioObjectUnknown)
        tap = AudioObjectID(kAudioObjectUnknown)
        meter.prepare(rate: 48000)
    }

    private func fail(_ step: String, _ status: OSStatus) {
        Self.logger.error("\(step, privacy: .public) failed: \(status)")
        stop()
    }

    /// Outside the main actor, as the sound arrives on a queue of its own.
    private nonisolated static func reader(_ meter: SoundMeter) -> AudioDeviceIOBlock {
        { _, input, _, _, _ in meter.read(input) }
    }

    /// The player and its helpers, which often make the sound for it.
    private static func sources(bundle: String?, pid: Int32?) -> [AudioObjectID] {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyProcessObjectList, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain
        )
        let system = AudioObjectID(kAudioObjectSystemObject)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var objects = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &objects) == noErr else { return [] }
        return objects.filter { object in
            if let pid, pid > 0, value(of: object, kAudioProcessPropertyPID, pid_t(0)) == pid { return true }
            guard let bundle, !bundle.isEmpty, let name = value(of: object, kAudioProcessPropertyBundleID, "" as CFString) as String? else { return false }
            return name == bundle || name.hasPrefix(bundle + ".")
        }
    }

    private static func value<Value>(of object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ initial: Value) -> Value? {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var value = initial, size = UInt32(MemoryLayout<Value>.size)
        let status = withUnsafeMutablePointer(to: &value) { AudioObjectGetPropertyData(object, &address, 0, nil, &size, $0) }
        return status == noErr ? value : nil
    }
}

/// Splits the sound into four bands and follows how each rises and falls
/// within its own range, so quiet songs move as much as loud ones.
final class SoundMeter: Sendable {
    private struct State {
        var rate: Double = 48000
        /// Low-pass filters at rising pitches. The first runs twice.
        var filters = SIMD4<Float>()
        var level = SIMD4<Float>()
        var lowest = SIMD4<Float>()
        var highest = SIMD4<Float>()
        /// What is shown: pulled toward the level by a spring that keeps its speed.
        var shown = SIMD4<Float>()
        var speed = SIMD4<Float>()
        /// The last second or so, to look back by the delay of the output.
        var history: [(time: TimeInterval, levels: SIMD4<Float>)] = []
        var heardAt: TimeInterval = -.infinity
    }

    private let state = OSAllocatedUnfairLock(initialState: State())

    func prepare(rate: Double) {
        state.withLock {
            $0 = State()
            $0.rate = max(rate, 8000)
        }
    }

    func levels(at time: TimeInterval) -> SIMD4<Float>? {
        state.withLock { state in
            // Without permission, macOS sends silence.
            guard time - state.heardAt < 1.5, let index = state.history.lastIndex(where: { $0.time <= time }) else { return nil }
            let last = state.history[index]
            guard time - last.time < 0.3 else { return nil }
            guard state.history.indices.contains(index + 1) else { return last.levels }
            // In between two measurements, as frames do not arrive with them.
            let next = state.history[index + 1]
            return last.levels + (next.levels - last.levels) * Float((time - last.time) / max(next.time - last.time, 0.001))
        }
    }

    func read(_ input: UnsafePointer<AudioBufferList>) {
        guard let buffer = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input)).first,
              let data = buffer.mData?.assumingMemoryBound(to: Float.self) else { return }
        let channels = max(Int(buffer.mNumberChannels), 1), count = Int(buffer.mDataByteSize) / MemoryLayout<Float>.size
        measure(UnsafeBufferPointer(start: data, count: count), channels: channels, at: ProcessInfo.processInfo.systemUptime)
    }

    func measure(_ samples: UnsafeBufferPointer<Float>, channels: Int, at time: TimeInterval) {
        let frames = samples.count / channels
        guard frames > 0 else { return }
        let before = state.withLock { ($0.filters, $0.rate) }
        var filters = before.0, power = SIMD4<Float>()
        func share(_ pitch: Double) -> Float { Float(1 - exp(-2 * Double.pi * pitch / before.1)) }
        let shares = SIMD4<Float>(share(130), share(130), share(500), share(2200))
        for index in stride(from: 0, to: frames * channels, by: channels) {
            let sample = samples[index]
            filters += (SIMD4(sample, filters[0], sample, sample) - filters) * shares
            let bands = SIMD4(filters[1], filters[2] - filters[0], filters[3] - filters[2], sample - filters[3])
            power += bands * bands
        }
        let after = filters, loud = (power / Float(frames)).squareRoot(), seconds = Double(frames) / before.1
        state.withLock {
            $0.filters = after
            if loud.max() > 0.0008 { $0.heardAt = time }
            func part(_ duration: Double) -> Float { Float(1 - exp(-seconds / duration)) }
            for band in 0..<4 {
                // Up at once, and down softly.
                $0.level[band] += (loud[band] - $0.level[band]) * part(loud[band] > $0.level[band] ? 0.018 : 0.11)
                let level = $0.level[band]
                $0.lowest[band] += (level - $0.lowest[band]) * part(level < $0.lowest[band] ? 0.08 : 2.5)
                $0.highest[band] += (level - $0.highest[band]) * part(level > $0.highest[band] ? 0.03 : 3)
            }
            // A sound that hardly changes has no wave.
            let range = pointwiseMax($0.highest - $0.lowest, pointwiseMax($0.highest * 0.3, SIMD4(repeating: 0.0008)))
            let target = (($0.level - $0.lowest) / range).clamped(lowerBound: .zero, upperBound: .one)
            // Without bounce, in small steps, as blocks can be long.
            let steps = max(Int((seconds / 0.004).rounded(.up)), 1), pull: Float = 26, step = Float(min(seconds, 0.1)) / Float(steps)
            for _ in 0..<steps {
                $0.speed += ((target - $0.shown) * pull * pull - $0.speed * 2 * pull) * step
                $0.shown += $0.speed * step
            }
            $0.history.append((time, $0.shown.clamped(lowerBound: .zero, upperBound: .one)))
            if $0.history.count > 220 { $0.history.removeFirst(100) }
        }
    }
}
