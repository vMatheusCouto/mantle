import AVFoundation
import Foundation
import Testing
@testable import LiveFeature

struct CallDetectorTests {
    private func process(_ id: String, microphone: Bool = false, sound: Bool = false) -> AudioProcess {
        AudioProcess(bundleID: id, usesMicrophone: microphone, playsSound: sound)
    }

    @Test func recognizesCallAppsAndTheirHelpers() {
        #expect(CallApp(process: "com.hnc.Discord.helper")?.bundleID == "com.hnc.Discord")
        #expect(CallApp(process: "com.apple.avconferenced")?.bundleID == "com.apple.FaceTime")
        #expect(CallApp(process: "com.hnc.DiscordOther") == nil)
        #expect(CallApp(process: "com.apple.VoiceMemos") == nil)
    }

    @Test func voiceMessagesAreNotCalls() {
        #expect(CallDetector.app(in: [process("net.whatsapp.WhatsApp", microphone: true)], current: nil) == nil)
        #expect(CallDetector.app(in: [process("net.whatsapp.WhatsApp", sound: true)], current: nil) == nil)
    }

    @Test func callsGoOnWhileMuted() throws {
        let split = [process("com.hnc.Discord.helper", microphone: true), process("com.hnc.Discord", sound: true)]
        let app = try #require(CallDetector.app(in: split, current: nil))
        #expect(app.bundleID == "com.hnc.Discord")
        #expect(CallDetector.app(in: [process("com.hnc.Discord", sound: true)], current: app) == app)
        #expect(CallDetector.app(in: [process("com.hnc.Discord")], current: app) == nil)
    }
}

@MainActor
struct LiveModuleTests {
    @Test func callsAnnounceOnceThenStayCompact() throws {
        let module = CallModule()
        #expect(module.compactPriority == nil && module.alertID == nil)
        module.show(Call(app: try #require(CallApp(process: "us.zoom.xos")), start: .now))
        #expect(module.compactPriority == .elevated && module.alertID == "us.zoom.xos")
        module.show(nil)
        #expect(module.compactPriority == nil && module.alertID == nil)
    }

    @Test func recordingKeepsItsStart() {
        let module = RecordingModule()
        let start = Date(timeIntervalSince1970: 0)
        module.update(isRecording: true, at: start)
        module.update(isRecording: true)
        #expect(module.startDate == start)
        module.update(isRecording: false)
        #expect(module.compactPriority == nil)
    }

    /// Records a corner of the screen, so it only runs when asked to.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["MANTLE_RECORDING"] != nil))
    func noticesARealRecording() async throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).mov")
        defer { try? FileManager.default.removeItem(at: file) }
        let module = RecordingModule()
        module.start()
        defer { module.stop() }
        let recorder = try Process.run(
            URL(filePath: "/usr/sbin/screencapture"),
            arguments: ["-x", "-v", "-V", "5", "-R", "0,0,40,40", file.path]
        )
        func wait(_ condition: () -> Bool) async throws {
            for _ in 0..<120 where !condition() { try await Task.sleep(for: .milliseconds(100)) }
            #expect(condition())
        }
        try await wait { module.startDate != nil }
        try await wait { !recorder.isRunning && module.startDate == nil }
    }
}

@MainActor
struct AudioProcessMonitorTests {
    /// Plays a silent sound, which needs a sound output, so it only runs when
    /// asked to.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["MANTLE_AUDIO"] != nil))
    func hearsWhenSoundStops() async throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).wav")
        defer { try? FileManager.default.removeItem(at: file) }
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 88200))
        buffer.frameLength = 88200
        try AVAudioFile(forWriting: file, settings: format.settings).write(from: buffer)

        var isPlaying: [Bool] = []
        let monitor = AudioProcessMonitor { _ in true }
        let player = try AVAudioPlayer(contentsOf: file)
        player.prepareToPlay()
        monitor.start { isPlaying.append(monitor.isPlaying(getpid())) }
        defer { monitor.stop() }
        player.play()
        for _ in 0..<150 where !(isPlaying.contains(true) && isPlaying.last == false) {
            try await Task.sleep(for: .milliseconds(100))
        }
        #expect(isPlaying.contains(true) && isPlaying.last == false)
    }
}
