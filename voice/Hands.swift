import Foundation

/// Our own tool for apps, a small program next to this one (hands/). Claude Code's own app control asks once for each app, whatever was
/// chosen. This one asks for nothing, so it is only there with "Never". It is also faster: 10 seconds to play an artist instead of 29 to 45.
enum Hands {
    static var program: URL { Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/hands") }
    static var isThere: Bool { FileManager.default.isExecutableFile(atPath: program.path) }

    /// What Claude Code has to be told, to offer it from the start.
    static func arguments(asksNever: Bool) -> [String] {
        guard asksNever, isThere, let servers = try? JSONSerialization.data(withJSONObject: ["mcpServers": ["hands": ["command": program.path, "alwaysLoad": true] as [String: Any]]]) else { return [] }
        return ["--mcp-config", String(decoding: servers, as: UTF8.self)]
    }
}
