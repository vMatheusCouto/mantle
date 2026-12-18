import AppKit
import ImageIO
import ScreenCaptureKit
import SwiftUI
import Testing
import UniformTypeIdentifiers
import VideoToolbox
@testable import MantleWindow

/// Records transitions frame by frame into `MANTLE_MOTION_DIR` for review.
@MainActor
@Suite(.enabled(if: ProcessInfo.processInfo.environment["MANTLE_MOTION_DIR"] != nil))
struct MotionCaptureTests {
    @Test func recordsTransitions() async throws {
        let directory = URL(filePath: try #require(ProcessInfo.processInfo.environment["MANTLE_MOTION_DIR"]))
        let stage = try NotchStage(background: LinearGradient(colors: [.orange, .pink, .blue], startPoint: .leading, endPoint: .trailing))
        defer { stage.panel.close() }
        // Updates are only streamed from a window that is on screen.
        stage.panel.level = .floating
        stage.panel.ignoresMouseEvents = true
        stage.panel.orderFrontRegardless()
        try await Task.sleep(for: .seconds(1))

        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        let window = try #require(content.windows.first { $0.windowID == CGWindowID(stage.panel.windowNumber) })
        let configuration = SCStreamConfiguration()
        configuration.width = 480
        configuration.height = 270
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: 60)
        configuration.showsCursor = false
        let recorder = Recorder()
        let stream = SCStream(filter: SCContentFilter(desktopIndependentWindow: window), configuration: configuration, delegate: nil)
        try stream.addStreamOutput(recorder, type: .screen, sampleHandlerQueue: recorder.queue)
        try await stream.startCapture()
        try await Task.sleep(for: .milliseconds(400))

        var events: [(name: String, time: Double)] = []
        func perform(_ name: String, _ action: () -> Void) async throws {
            events.append((name, CACurrentMediaTime()))
            action()
            try await Task.sleep(for: .milliseconds(800))
        }
        try await perform("1-open") { stage.model.open() }
        try await perform("2-switch") { stage.registry.select("timer") }
        try await perform("3-back") { stage.registry.select("media") }
        try await perform("4-close") { stage.model.close() }
        try await stream.stopCapture()

        let frames = recorder.queue.sync { recorder.frames }
        let start = try #require(events.first).time
        print("MOTION \(frames.count) frames, first \((frames.first?.time ?? 0) - start) s, last \((frames.last?.time ?? 0) - start) s")
        #expect(frames.count { $0.time >= start } > 60)
        for frame in frames {
            guard let event = events.last(where: { $0.time <= frame.time }) else { continue }
            let offset = String(format: "%04d", Int((frame.time - event.time) * 1000))
            let url = directory.appending(path: "\(event.name)-\(offset).png")
            let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
            CGImageDestinationAddImage(destination, frame.image, nil)
            #expect(CGImageDestinationFinalize(destination))
        }
    }
}

/// Frames are only touched on `queue`.
private final class Recorder: NSObject, SCStreamOutput, @unchecked Sendable {
    let queue = DispatchQueue(label: "motion-capture")
    private(set) var frames: [(time: Double, image: CGImage)] = []

    func stream(_ stream: SCStream, didOutputSampleBuffer buffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard let pixels = buffer.imageBuffer else { return }
        var image: CGImage?
        VTCreateCGImageFromCVPixelBuffer(pixels, options: nil, imageOut: &image)
        // The image shares the stream's buffer, and holding those stalls it.
        guard let image, let copy = Self.copy(image) else { return }
        frames.append((buffer.presentationTimeStamp.seconds, copy))
    }

    private static func copy(_ image: CGImage) -> CGImage? {
        let context = CGContext(
            data: nil,
            width: image.width,
            height: image.height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
        context?.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return context?.makeImage()
    }
}
