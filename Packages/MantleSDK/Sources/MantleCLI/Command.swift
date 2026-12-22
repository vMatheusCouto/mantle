import Foundation
import MantleSDK

struct UsageError: Error, Equatable { let message: String }

enum Command: Equatable {
    case help
    case post(Activity)
    case end(String)
    /// Shows an activity for as long as a program runs.
    case run(Activity, program: [String])
    /// Follows a coding agent through its hooks.
    case agent(name: String)

    static let usage = """
    Shows activities in the Mantle notch.

    usage:
      mantle post --id <id> --title <title> [options]
      mantle end --id <id>
      mantle run --title <title> [options] -- <program> [arguments]
      mantle agent [--name <name>]   reads a hook event from standard input

    options:
      --subtitle <text>
      --symbol <name>        SF Symbol name
      --progress <0-1>       or "indeterminate"
      --countdown <seconds>
      --priority <level>     low, normal or high
      --stale-after <seconds>
      --open <yes|no>        open the notch for a moment to show it
    """

    init(arguments: [String]) throws {
        guard let name = arguments.first, !["help", "-h", "--help"].contains(name) else {
            self = .help
            return
        }
        var rest = arguments.dropFirst()
        var program: [String] = []
        if let separator = rest.firstIndex(of: "--") {
            program = Array(rest[(separator + 1)...])
            rest = rest[..<separator]
        }
        var options = try Self.parse(Array(rest))
        switch name {
        case "post":
            let id = try options.require("id")
            self = .post(try Self.activity(id: id, &options))
        case "end":
            self = .end(try options.require("id"))
        case "run":
            guard !program.isEmpty else { throw UsageError(message: "run needs a program after --") }
            let id = options.take("id") ?? UUID().uuidString
            var activity = try Self.activity(id: id, &options)
            if activity.progress == nil { activity.progress = .indeterminate }
            self = .run(activity, program: program)
        case "agent":
            self = .agent(name: options.take("name") ?? "Agent")
        default:
            throw UsageError(message: "unknown command: \(name)")
        }
        if name != "run", !program.isEmpty { throw UsageError(message: "unexpected arguments after --") }
        if let extra = options.values.keys.sorted().first { throw UsageError(message: "unknown option: --\(extra)") }
    }

    private struct Options {
        var values: [String: String] = [:]
        mutating func take(_ name: String) -> String? { values.removeValue(forKey: name) }
        mutating func require(_ name: String) throws -> String {
            guard let value = take(name), !value.isEmpty else { throw UsageError(message: "missing --\(name)") }
            return value
        }
        mutating func number(_ name: String) throws -> Double? {
            guard let text = take(name) else { return nil }
            guard let value = Double(text), value.isFinite, value >= 0 else {
                throw UsageError(message: "--\(name) needs a number")
            }
            return value
        }
    }

    private static func parse(_ arguments: [String]) throws -> Options {
        var options = Options()
        var iterator = arguments.makeIterator()
        while let flag = iterator.next() {
            guard flag.hasPrefix("--") else { throw UsageError(message: "unexpected argument: \(flag)") }
            guard let value = iterator.next() else { throw UsageError(message: "\(flag) needs a value") }
            options.values[String(flag.dropFirst(2))] = value
        }
        return options
    }

    private static func activity(id: String, _ options: inout Options) throws -> Activity {
        var activity = Activity(
            id: id,
            title: try options.require("title"),
            subtitle: options.take("subtitle"),
            symbolName: options.take("symbol") ?? "app.badge"
        )
        if options.values["progress"] == "indeterminate" {
            _ = options.take("progress")
            activity.progress = .indeterminate
        } else if let fraction = try options.number("progress") {
            guard fraction <= 1 else { throw UsageError(message: "--progress must be between 0 and 1") }
            activity.progress = .determinate(fraction)
        }
        if let seconds = try options.number("countdown") {
            activity.progress = .countdown(until: .now.addingTimeInterval(seconds))
        }
        switch options.take("priority") {
        case nil, "normal": activity.priority = .normal
        case "low": activity.priority = .low
        case "high": activity.priority = .high
        case let level?: throw UsageError(message: "unknown priority: \(level)")
        }
        activity.staleAfter = try options.number("stale-after")
        switch options.take("open") {
        case nil, "no": break
        case "yes": activity.opensNotch = true
        case let value?: throw UsageError(message: "--open needs yes or no, not \(value)")
        }
        return activity
    }
}
