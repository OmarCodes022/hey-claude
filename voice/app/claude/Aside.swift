import Foundation

/// What goes on beside the turn he is in, read from single lines of the transcript: work that was moved behind, how it ended, and a
/// request that got in while he was busy. Seen with Claude Code 2.1.358.
enum Aside: Equatable {
    case began(_ id: String, _ title: String?)
    case ended(_ id: String, _ end: Behind.End)
    case waits(_ text: String)  // a request came, and he is not there yet
    case asked(_ text: String)

    static func read(_ entry: [String: Any]) -> Aside? {
        switch entry["type"] as? String {
        case "queue-operation": ending(entry)
        case "attachment": request(entry["attachment"] as? [String: Any] ?? [:])
        case "user": beginning(entry)
        default: nil
        }
    }

    /// The end always stands here first. In the middle of a turn there is no other line of it.
    private static func ending(_ entry: [String: Any]) -> Aside? {
        guard entry["operation"] as? String == "enqueue", let text = entry["content"] as? String else { return nil }
        if !text.hasPrefix("<"), !text.hasPrefix("User (voice): "), !text.hasPrefix("Claude (voice): "), !text.contains(Relay.mark) { return .waits(text) }
        guard text.hasPrefix("<task-notification"), let id = tag("task-id", text) else { return nil }
        let ends: [String: Behind.End] = ["completed": .done, "failed": .failed, "error": .failed, "killed": .lost, "stopped": .lost]  // by whom does not stand here. When he did it himself, his tool says so
        guard let end = tag("status", text).flatMap({ ends[$0] }) else { return nil }  // it only tells how far it is
        return .ended(id, end)
    }

    private static func request(_ part: [String: Any]) -> Aside? {
        guard part["type"] as? String == "queued_command", part["commandMode"] as? String != "task-notification" else { return nil }
        let blocks = part["prompt"] as? [[String: Any]]
        let text = (part["prompt"] as? String ?? blocks?.compactMap { $0["text"] as? String }.joined(separator: " ") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty || text.hasPrefix("<") ? nil : .asked(text)
    }

    private static func beginning(_ entry: [String: Any]) -> Aside? {
        if let result = entry["toolUseResult"] as? [String: Any] {
            if let id = result["backgroundTaskId"] as? String { return .began(id, nil) }
            if result["status"] as? String == "async_launched", let id = result["agentId"] as? String { return .began(id, result["description"] as? String) }
            if let id = result["task_id"] as? String, result["task_type"] != nil, ["is stopped", "Successfully stopped"].contains(where: { (result["message"] as? String)?.contains($0) == true }) { return .ended(id, .stopped) }
        }
        // A tool can answer with any words. So only the whole sentence of Claude Code counts, and only at the beginning.
        guard let blocks = (entry["message"] as? [String: Any])?["content"] as? [[String: Any]] else { return nil }
        guard entry["toolUseResult"] as? [String: Any] == nil else { return nil }  // a command or a page: those have a result of their own form
        for block in blocks where block["type"] as? String == "tool_result" {
            guard let parts = block["content"] as? [[String: Any]], parts.count == 1, let text = parts[0]["text"] as? String else { continue }
            guard text.hasPrefix("MCP tool \""), let at = text.range(of: moved, options: .regularExpression) else { continue }
            return .began(String(text[at].components(separatedBy: "as task ").last?.split(separator: " ").first ?? ""), nil)
        }
        return nil
    }
    private static let moved = #"^MCP tool "[^"]+" (was|is still running after \d+s\. It was) moved to the background as task \w+ (so that|and keeps running)"#

    private static func tag(_ name: String, _ text: String) -> String? {
        guard let from = text.range(of: "<\(name)>"), let to = text.range(of: "</\(name)>", range: from.upperBound..<text.endIndex) else { return nil }
        return String(text[from.upperBound..<to.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
