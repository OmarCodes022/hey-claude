import Foundation

/// What Claude is busy with, in a few words, from the tool that it has just taken. For the pop-up, so that you never have to guess.
enum Doing {
    static func words(_ tool: String, _ input: [String: Any]) -> String {
        let name = tool.split(separator: "_").last.map(String.init) ?? tool
        if tool.hasSuffix("__act") {
            let steps = input["steps"] as? [[String: Any]] ?? []
            guard let app = steps.lazy.compactMap({ $0["app"] as? String }).last ?? input["app"] as? String else { return shown("Looking at your screen") }
            return shown(steps.isEmpty ? "Looking at \(app)" : "In \(app)")
        }
        if tool.contains("chrome") || tool.contains("rowser") { return shown("In your browser") }
        switch name {
        case "WebSearch": return shown((input["query"] as? String).map { "Looking up \u{201C}\($0.prefix(20))\u{201D}" } ?? "Looking it up")
        case "WebFetch", "fetch": return shown("Reading a page")
        case "Read", "Glob", "Grep": return shown("Reading files")
        case "Write", "Edit", "NotebookEdit": return shown("Writing a file")
        case "Bash": return shown("Running a command")
        case "Agent", "Task": return shown("Somebody helps with it")
        case "ToolSearch": return shown("Looking for the right tool")
        default: return shown("Working")
        }
    }
}
