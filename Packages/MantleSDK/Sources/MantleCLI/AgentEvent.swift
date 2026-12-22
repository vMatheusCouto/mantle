import Foundation
import MantleSDK

/// An event a coding agent reports to its hooks, as JSON on standard input.
struct AgentEvent: Decodable, Equatable {
    let name: String
    let session: String
    var directory: String?
    var tool: String?
    var message: String?

    private enum CodingKeys: String, CodingKey {
        case name = "hook_event_name"
        case session = "session_id"
        case directory = "cwd"
        case tool = "tool_name"
        case message
    }

    /// What to do in the notch, or nil for events that change nothing.
    func command(agent: String) -> Command? {
        let id = "agent-" + session.prefix(100)
        let folder = directory.map { URL(filePath: $0).lastPathComponent } ?? ""
        var activity = Activity(id: id, title: folder.isEmpty || folder == "/" ? agent : folder, symbolName: "sparkles")
        switch name {
        case "UserPromptSubmit", "PostToolUse":
            activity.subtitle = "\(agent) is working"
            activity.progress = .indeterminate
            activity.staleAfter = 15 * 60
        case "PreToolUse":
            activity.subtitle = tool.map { "\(agent) is using \($0)" } ?? "\(agent) is working"
            activity.progress = .indeterminate
            activity.staleAfter = 15 * 60
        case "Notification", "PermissionRequest":
            activity.subtitle = message ?? "\(agent) needs your attention"
            activity.symbolName = "exclamationmark.bubble.fill"
            activity.priority = .high
            activity.opensNotch = true
            activity.staleAfter = 15 * 60
        case "Stop":
            activity.subtitle = "\(agent) finished"
            activity.symbolName = "checkmark.circle.fill"
            activity.staleAfter = 10
            activity.opensNotch = true
        case "SessionEnd":
            return .end(id)
        default:
            return nil
        }
        return .post(activity)
    }
}
