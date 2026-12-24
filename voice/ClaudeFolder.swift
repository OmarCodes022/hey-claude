import Foundation

/// Where Claude Code keeps its settings and conversations. Some people moved it, and only their shell knows where to.
enum ClaudeFolder {
    nonisolated(unsafe) private(set) static var url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude")

    /// Gives back whether it is another one than the usual.
    static func look() async -> Bool {
        let answer = await Checks.shell("printf 'folder:%s\\n' \"$CLAUDE_CONFIG_DIR\"", seconds: 8)
        guard let path = answer.split(separator: "\n").last(where: { $0.hasPrefix("folder:/") })?.dropFirst(7) else { return false }
        url = URL(fileURLWithPath: String(path))
        return true
    }
}
