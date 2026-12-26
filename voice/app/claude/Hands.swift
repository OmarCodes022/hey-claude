import Foundation

/// Our own tool for apps: Mitten (voice/mitten), a small program next to this one. Claude Code's own app control asks once for each app, whatever was
/// chosen. This one asks for nothing, so it is only there with "Never". It is also faster: 10 seconds to play an artist instead of 29 to 45.
enum Hands {
    static var program: URL { Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/hands") }
    static var isThere: Bool { FileManager.default.isExecutableFile(atPath: program.path) }

    /// Clicking and typing through System Events is slower, and macOS asks for it in a window. Nobody may be there to answer, and the command
    /// then waits for two minutes. So with our own tool there is no such detour.
    /// It looks at each command before it runs, in about 10 ms. A rule of Claude Code is not enough: it misses a text over several lines.
    static func barred(asksNever: Bool) -> String? { asksNever && isThere ? noDetour : nil }
    static let noDetour = "if /usr/bin/grep -qiE 'System Events|com\\.apple\\.systemevents'; then echo '\(insteadOf)' >&2; exit 2; fi"
    private static let insteadOf = "System Events is switched off here, because macOS would stop and ask the user. Use act (of hands) for this app: look at its window with no steps, then do all steps in one call."

    /// What Claude Code has to be told, to offer it from the start. This app is closed to it: Claude changes its settings with a command, and
    /// must not press the buttons with which you answer.
    static func arguments(asksNever: Bool) -> [String] {
        guard asksNever, isThere, let servers = try? JSONSerialization.data(withJSONObject: ["mcpServers": ["hands": ["command": program.path, "args": ["--closed", "local.claude-voice"], "alwaysLoad": true] as [String: Any]]]) else { return [] }
        return ["--mcp-config", String(decoding: servers, as: UTF8.self)]
    }
}
