import Foundation
import MantleSDK

@main
struct MantleCLI {
    static func main() async {
        do {
            let command = try Command(arguments: Array(CommandLine.arguments.dropFirst()))
            exit(try await perform(command))
        } catch let error as UsageError {
            fail("\(error.message)\nRun \"mantle help\" for usage.", code: 64)
        } catch {
            fail(error.localizedDescription, code: 69)
        }
    }

    private static func perform(_ command: Command) async throws -> Int32 {
        switch command {
        case .help:
            print(Command.usage)
        case .post(let activity):
            try await MantleClient().publish(activity)
        case .end(let id):
            try await MantleClient().end(id)
        case .run(let activity, let program):
            // The program matters more than the notch, so it runs regardless.
            let client = MantleClient()
            try? await client.publish(activity)
            let status = try await run(program)
            try? await client.end(activity.id)
            return status
        case .agent(let name):
            // Never fails or prints, because agents act on both.
            let input = (try? FileHandle.standardInput.readToEnd()) ?? Data()
            switch (try? JSONDecoder().decode(AgentEvent.self, from: input))?.command(agent: name) {
            case .post(let activity): try? await MantleClient().publish(activity)
            case .end(let id): try? await MantleClient().end(id)
            default: break
            }
        }
        return 0
    }

    private static func run(_ program: [String]) async throws -> Int32 {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/env")
        process.arguments = program
        // Ctrl-C reaches the program; this process stays to clean up.
        signal(SIGINT, SIG_IGN)
        return try await withCheckedThrowingContinuation { continuation in
            process.terminationHandler = { process in
                let status = process.terminationStatus
                continuation.resume(returning: process.terminationReason == .uncaughtSignal ? 128 + status : status)
            }
            do { try process.run() } catch {
                process.terminationHandler = nil
                continuation.resume(throwing: error)
            }
        }
    }

    private static func fail(_ message: String, code: Int32) -> Never {
        FileHandle.standardError.write(Data("mantle: \(message)\n".utf8))
        exit(code)
    }
}
