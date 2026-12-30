import CoreGraphics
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
    /// Most commands control no app, and end after the first look.
    static var noDetour: String {
        "c=$(/bin/cat); if printf %s \"$c\" | /usr/bin/grep -qiE 'System Events|com\\.apple\\.systemevents'; then echo '\(insteadOf)' >&2; exit 2; fi; "
            + "if printf %s \"$c\" | /usr/bin/grep -qiE 'tell +app|Application\\('; then printf %s \"$c\" | '\(Bundle.main.executablePath!)' --would-ask; fi"
    }
    /// Said to Claude when macOS would ask you whether this app may control another one.
    static func wouldAsk(_ app: String) -> String {
        "macOS would stop here and ask the user whether \(app) may be controlled. Use act (of hands) for \(app), which needs no yes: it has the menu bar, buttons, tabs, fields and shortcuts, all in one call. Only when act has failed at it, run the script again with the comment -- ask in it."
    }
    private static let insteadOf = "System Events is switched off here, because macOS would stop and ask the user. Use act (of hands) for this app: look at its window with no steps, then do all steps in one call."

    /// What Claude Code has to be told, to offer it from the start. This app is closed to it: Claude changes its settings with a command, and
    /// must not press the buttons with which you answer.
    /// sees: you gave the right to see the screen. macOS asked its second question about it in the setup, so none comes later for a game.
    /// There while you say something. Mitten sends, buys and deletes nothing then.
    static var talking: URL { Settings.folder.appendingPathComponent("talking") }
    static func arguments(asksNever: Bool, sees: Bool = CGPreflightScreenCaptureAccess()) -> [String] {
        guard asksNever, isThere, let servers = try? JSONSerialization.data(withJSONObject: ["mcpServers": ["hands": ["command": program.path, "args": (sees ? ["--pictures"] : []) + ["--learn", Ways.recipes.path, "--hold-while", talking.path, "--closed", "local.claude-voice"], "alwaysLoad": true] as [String: Any]]]) else { return [] }
        return ["--mcp-config", String(decoding: servers, as: UTF8.self)]
    }
}
