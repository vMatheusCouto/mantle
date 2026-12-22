import Foundation
import MantleSDK
import Testing
@testable import MantleCLI

struct AgentEventTests {
    private func command(_ json: String) throws -> Command? {
        try JSONDecoder().decode(AgentEvent.self, from: Data(json.utf8)).command(agent: "Agent")
    }

    private func activity(_ event: String, extra: String = "") throws -> Activity? {
        let json = #"{"hook_event_name":"\#(event)","session_id":"s1","cwd":"/work/app","unknown":[1]\#(extra)}"#
        guard case .post(let activity) = try command(json) else { return nil }
        return activity
    }

    @Test func followsASessionFromStartToFinish() throws {
        let working = try #require(try activity("UserPromptSubmit"))
        #expect(working.id == "agent-s1")
        #expect(working.title == "app")
        #expect(working.progress == .indeterminate)

        let waiting = try #require(try activity("Notification", extra: #","message":"Allow this command?""#))
        #expect(waiting.id == working.id)
        #expect(waiting.subtitle == "Allow this command?")
        #expect(waiting.priority == .high)
        #expect(waiting.opensNotch && !working.opensNotch)

        let finished = try #require(try activity("Stop"))
        #expect(finished.progress == nil)
        #expect(finished.staleAfter == 10)
        #expect(finished.opensNotch)
        #expect(try command(#"{"hook_event_name":"SessionEnd","session_id":"s1"}"#) == .end("agent-s1"))
    }

    @Test func ignoresOtherEventsAndNamesTheAgentWithoutAFolder() throws {
        #expect(try command(#"{"hook_event_name":"SubagentStop","session_id":"s1"}"#) == nil)
        guard case .post(let activity) = try command(#"{"hook_event_name":"Stop","session_id":"s1"}"#) else {
            Issue.record("expected an activity")
            return
        }
        #expect(activity.title == "Agent")
    }

    @Test func readsTheAgentName() throws {
        #expect(try Command(arguments: ["agent", "--name", "Helper"]) == .agent(name: "Helper"))
        #expect(try Command(arguments: ["agent"]) == .agent(name: "Agent"))
    }
}
