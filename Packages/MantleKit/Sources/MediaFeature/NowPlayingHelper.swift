import Foundation

public struct NowPlayingHelperLocation: Sendable {
    let script: URL
    let library: URL

    public init(script: URL, library: URL) {
        self.script = script
        self.library = library
    }
}

enum MediaCommand: Sendable, Equatable {
    case play, toggle, next, previous
    case seek(TimeInterval)

    /// Names the player it is for, as another may become current meanwhile.
    func line(for pid: Int32) -> String {
        switch self {
        case .play: "play \(pid)\n"
        case .toggle: "toggle \(pid)\n"
        case .next: "next \(pid)\n"
        case .previous: "previous \(pid)\n"
        case .seek(let position): "seek \(pid) \(position)\n"
        }
    }
}

/// Runs the helper process and turns its output into messages.
///
/// The helper exits when its input closes, so it cannot be left behind even
/// if Mantle is killed.
@MainActor
final class NowPlayingHelper {
    private let location: NowPlayingHelperLocation
    private var process: Process?
    private var input: FileHandle?

    init(location: NowPlayingHelperLocation) { self.location = location }

    /// Finishes when the helper exits.
    func messages() throws -> AsyncStream<MediaUpdate> {
        let process = Process()
        let output = Pipe()
        let input = Pipe()
        process.executableURL = URL(filePath: "/usr/bin/perl")
        process.arguments = [location.script.path, location.library.path]
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        // A write after the helper dies must fail, not end the app.
        _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        try process.run()
        self.process = process
        self.input = input.fileHandleForWriting

        return AsyncStream { continuation in
            let reader = LineReader()
            output.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                guard !data.isEmpty else {
                    handle.readabilityHandler = nil
                    continuation.finish()
                    return
                }
                for message in reader.read(data) { continuation.yield(message) }
            }
        }
    }

    func send(_ command: MediaCommand, to pid: Int32) {
        try? input?.write(contentsOf: Data(command.line(for: pid).utf8))
    }

    func stop() {
        try? input?.close()
        input = nil
        if process?.isRunning == true { process?.terminate() }
        process = nil
    }
}

/// Only touched from the serial queue that calls the readability handler.
private final class LineReader: @unchecked Sendable {
    private var buffer = LineBuffer()
    private let decoder = JSONDecoder()

    func read(_ data: Data) -> [MediaUpdate] {
        buffer.append(data).compactMap { try? decoder.decode(MediaUpdate.self, from: $0) }
    }
}
