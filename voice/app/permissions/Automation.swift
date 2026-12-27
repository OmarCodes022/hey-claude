import AppKit

/// macOS asks once for each app that a script wants to control, in a window that only you can answer. No setting covers all apps at once.
/// So before a script runs, this looks whether macOS would ask. If so, Claude is sent to its own tool, which needs no such yes.
enum Automation {
    /// Apps that a command wants to control. Only bringing one to the front needs no permission.
    static func apps(in command: String) -> [String] {
        let text = command.replacingOccurrences(of: "\\\"", with: "\"").replacingOccurrences(of: "\\n", with: "\n")
        guard text.range(of: #"(^|[^\w-])osascript\b"#, options: .regularExpression) != nil else { return [] }  // it is only written about
        guard !text.contains("-- ask") else { return [] }  // Claude has found no other way, so macOS may ask
        let gap = #"(\s|'|-e\b)+"#, does = "(activate|launch|reopen)"
        let harmless = #"tell\s+app(lication)?\s+(id\s+)?"[^"]+"(\s+to\s+"# + does + #"\b|"# + gap + does + gap + #"end\s+tell)"#
        let rest = text.replacingOccurrences(of: harmless, with: "", options: [.regularExpression, .caseInsensitive])
        return found(#"(?:\b(?:quit|tell)|(?<!\bid )(?<!version )(?<!name )\bof)\s+app(?:lication)?\s+(?:id\s+)?"([^"]+)""#, rest) + (rest.contains("JavaScript") ? found(#"\bApplication\(["']([^"']+)["']\)"#, rest) : [])
    }
    private static func found(_ pattern: String, _ text: String) -> [String] {
        let all = try! NSRegularExpression(pattern: pattern, options: .caseInsensitive).matches(in: text, range: NSRange(text.startIndex..., in: text))
        return all.compactMap { Range($0.range(at: 1), in: text).map { String(text[$0]) } }
    }

    /// The first of them that macOS has no yes for yet. It asks nothing.
    static func unknown(in command: String) -> String? { apps(in: command).first { !isAllowed($0) } }

    private static func isAllowed(_ name: String) -> Bool {
        let own = ["system events", "com.apple.systemevents"]
        guard !own.contains(name.lowercased()) else { return true }  // refused before, for another reason
        let app = NSWorkspace.shared.runningApplications.first { $0.localizedName?.lowercased() == name.lowercased() || $0.bundleIdentifier?.lowercased() == name.lowercased() || $0.bundleURL?.deletingPathExtension().lastPathComponent.lowercased() == name.lowercased() }
        guard let id = app?.bundleIdentifier else { return false }  // it is opened by the script, and then macOS asks
        let target = NSAppleEventDescriptor(bundleIdentifier: id)
        return AEDeterminePermissionToAutomateTarget(target.aeDesc, typeWildCard, typeWildCard, false) == noErr
    }
}
