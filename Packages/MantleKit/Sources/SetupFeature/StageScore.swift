import AVFoundation

/// The song of the setup and the clock everything moves to. Without sound the
/// clock runs all the same.
@MainActor
final class StageScore {
    enum Layer: String, CaseIterable { case air, motion, pulse }

    static let beat = 0.75
    /// Leads into the first chord.
    static let swell = beat * 2
    private static let volume: Float = 0.7

    var isMuted = false { didSet { fade(to: 0.3) } }
    /// Follows the bar in the notch where the setup shows it.
    var level: Float = 1 { didSet { if level != oldValue { fade(to: 0.25) } } }
    private var layers: Set<Layer> = [.air]
    private var isOver = false

    /// When the first chord is heard.
    private var origin: CFTimeInterval?
    private let engine: AVAudioEngine?
    private var nodes: [Layer: AVAudioPlayerNode] = [:]
    private var loops: [Layer: AVAudioPCMBuffer] = [:]
    private var opening: AVAudioPCMBuffer?
    private let last = AVAudioPlayerNode()
    private var ending: AVAudioPCMBuffer?
    private var volumes: [Layer: Float] = [:]
    private var fading: Task<Void, Never>?
    private var observer: NSObjectProtocol?

    /// - Parameter isHeard: Whether it plays, or only keeps time.
    init(isHeard: Bool) {
        engine = isHeard ? AVAudioEngine() : nil
        guard let engine else { return }
        opening = Self.buffer("swell")
        ending = Self.buffer("ending")
        engine.attach(last)
        engine.connect(last, to: engine.mainMixerNode, format: ending?.format)
        for layer in Layer.allCases {
            guard let loop = Self.buffer(layer.rawValue) else { continue }
            let node = AVAudioPlayerNode()
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: loop.format)
            node.volume = 0
            nodes[layer] = node
            loops[layer] = loop
        }
        // Ready before it is needed, so starting never delays a frame.
        engine.prepare()
        try? engine.start()
        // Other headphones or speakers stop the engine.
        observer = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.resume() }
        }
    }

    isolated deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        engine?.stop()
    }

    // MARK: Time

    /// Seconds since the first chord. Negative during the swell.
    var time: Double { origin.map { CACurrentMediaTime() - $0 } ?? 0 }

    func start(withSwell: Bool) {
        guard origin == nil else { return }
        let lead = 0.05 + (withSwell ? Self.swell : 0)
        let host = CACurrentMediaTime() + lead
        // Counts from when it reaches the ear, not from when it leaves the app.
        origin = host + (engine?.outputNode.presentationLatency ?? 0)
        if withSwell, let opening, let air = nodes[.air] {
            air.volume = target(.air)
            volumes[.air] = air.volume
            air.scheduleBuffer(opening, at: nil)
        }
        for (layer, node) in nodes {
            guard let loop = loops[layer] else { continue }
            let hasOpening = withSwell && layer == .air && opening != nil
            node.scheduleBuffer(loop, at: nil, options: .loops)
            node.play(at: AVAudioTime(hostTime: AVAudioTime.hostTime(forSeconds: hasOpening ? host - Self.swell : host)))
        }
        fade(to: 0.4)
    }

    /// Waits for the next beat that counts, at least a moment from now.
    func next(_ beats: Int = 1, after delay: Double = 0) async throws {
        let step = Double(beats) * Self.beat
        let due = ((time + delay) / step).rounded(.up) * step
        try await Task.sleep(for: .seconds(max(due - time, 0)))
    }

    private func resume() {
        guard let engine, let origin, !isOver else { return }
        try? engine.start()
        guard engine.isRunning else { return }
        let host = CACurrentMediaTime() + 0.1
        for (layer, node) in nodes {
            guard let loop = loops[layer] else { continue }
            node.stop()
            // Rejoins where the song would be by now.
            let frames = Int(loop.frameLength), elapsed = max(host - origin, 0)
            let position = Int(elapsed * loop.format.sampleRate) % frames
            if let rest = loop.dropping(position) { node.scheduleBuffer(rest, at: nil) }
            node.scheduleBuffer(loop, at: nil, options: .loops)
            node.play(at: AVAudioTime(hostTime: AVAudioTime.hostTime(forSeconds: host)))
        }
    }

    // MARK: Loudness

    /// Layers join and leave under what already plays.
    func play(_ layers: Set<Layer>, over duration: Double = 1.5) {
        guard !isOver else { return }
        self.layers = layers
        fade(to: duration)
    }

    /// Rings out on a last chord, even after the stage is gone.
    func end() {
        guard !isOver else { return }
        isOver = true
        fading?.cancel()
        guard let engine, engine.isRunning else { return }
        let isHeard = origin != nil && !isMuted && time > 0
        let wait = isHeard ? (time / Self.beat).rounded(.up) * Self.beat - time : 0
        if isHeard, let ending {
            last.volume = Self.volume
            last.scheduleBuffer(ending, at: nil)
            last.play(at: AVAudioTime(hostTime: AVAudioTime.hostTime(forSeconds: CACurrentMediaTime() + wait)))
        }
        let from = volumes
        // Holds on to the engine until the chord has faded.
        Task {
            try? await Task.sleep(for: .seconds(wait))
            // The song gives way under it.
            for step in 1...45 {
                let rest = 1 - Float(step) / 45
                for (layer, node) in nodes { node.volume = (from[layer] ?? 0) * rest * rest }
                try? await Task.sleep(for: .seconds(0.04))
            }
            if isHeard { try? await Task.sleep(for: .seconds(8)) }
            engine.stop()
        }
    }

    private func target(_ layer: Layer) -> Float { layers.contains(layer) && !isMuted ? Self.volume * level : 0 }

    private func fade(to duration: Double) {
        guard !nodes.isEmpty, !isOver else { return }
        fading?.cancel()
        let from = volumes
        fading = Task {
            let steps = max(Int(duration * 30), 1)
            for step in 1...steps {
                try? await Task.sleep(for: .seconds(duration / Double(steps)))
                guard !Task.isCancelled else { return }
                let progress = Float(step) / Float(steps)
                for (layer, node) in nodes {
                    let start = from[layer] ?? 0
                    let volume = start + (target(layer) - start) * progress
                    node.volume = volume
                    volumes[layer] = volume
                }
            }
        }
    }

    private static func buffer(_ name: String) -> AVAudioPCMBuffer? {
        guard let url = Bundle.module.url(forResource: name, withExtension: "m4a"), let file = try? AVAudioFile(forReading: url),
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)) else { return nil }
        try? file.read(into: buffer)
        return buffer.frameLength > 0 ? buffer : nil
    }
}

extension AVAudioPCMBuffer {
    fileprivate func dropping(_ frames: Int) -> AVAudioPCMBuffer? {
        let count = Int(frameLength) - frames
        guard count > 0, let source = floatChannelData,
              let rest = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)), let target = rest.floatChannelData else { return nil }
        rest.frameLength = AVAudioFrameCount(count)
        for channel in 0..<Int(format.channelCount) { target[channel].update(from: source[channel] + frames, count: count) }
        return rest
    }
}
