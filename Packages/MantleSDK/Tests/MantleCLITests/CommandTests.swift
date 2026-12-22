import MantleSDK
import Testing
@testable import MantleCLI

struct CommandTests {
    @Test func parsesAPost() throws {
        let command = try Command(arguments: ["post", "--id", "a", "--title", "Build", "--progress", "0.5", "--priority", "high"])
        #expect(command == .post(Activity(id: "a", title: "Build", symbolName: "app.badge", progress: .determinate(0.5), priority: .high)))
    }

    @Test func runKeepsTheProgramArgumentsIntact() throws {
        let command = try Command(arguments: ["run", "--id", "a", "--title", "Build", "--", "make", "--title", "x"])
        guard case .run(let activity, let program) = command else { Issue.record("not a run"); return }
        #expect(program == ["make", "--title", "x"])
        #expect(activity.progress == .indeterminate)
    }

    @Test(arguments: [
        ["post", "--id", "a"],
        ["post", "--id", "a", "--title", "t", "--progress", "2"],
        ["post", "--id", "a", "--title", "t", "--bogus", "x"],
        ["post", "--id", "a", "--title", "t", "--open", "maybe"],
        ["run", "--title", "t"],
        ["end"],
        ["dance"],
    ])
    func rejectsBadInput(_ arguments: [String]) {
        #expect(throws: UsageError.self) { try Command(arguments: arguments) }
    }
}
