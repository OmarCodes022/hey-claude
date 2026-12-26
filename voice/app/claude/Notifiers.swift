import Foundation

/// Many people have something that pings when Claude Code is done. In this app Claude tells you that itself, so each ping would come on
/// top, and Claude would wait for it. Claude Code cannot leave out single hooks for one session. So the app puts a condition in front
/// of those that ping: everywhere else they go on as before.
enum Notifiers {
    private static let start = "if [ -z \"$CLAUDE_VOICE\" ]; then ", end = "\nfi"
    private static let events: Set = ["Stop", "SubagentStop", "Notification", "PermissionRequest"]
    /// Programs that do nothing but make themselves noticed.
    private static let pingers: Set = ["afplay", "say", "terminal-notifier", "ntfy", "growlnotify", "paplay", "alerter"]
    private static let runners: Set = ["node", "python", "python3", "bash", "sh", "zsh", "ruby", "bun", "deno", "perl", "osascript"]
    private static let name = #"notif(y|ier|ication)|\b(ping|chime|beep|ding)\b"#, noName = #"guard|block|polic|secur|audit|protect|deny|lint|test|commit"#
    /// What one finds in a script that does more: it decides something, stops something, or works on files.
    private static let more = #"hookSpecificOutput|permissionDecision|"?decision"?\s*[:=]|"?behavior"?\s*[:=]|additionalContext|stopReason|exitCode|\bexit\b *\(? *([1-9]|\$|[A-Za-z_])|\bgit\b|\b(npm|npx|pnpm|yarn|pytest|cargo|make|rm|curl)\b"#

    static var file: URL { ClaudeFolder.url.appendingPathComponent("settings.json").resolvingSymlinksInPath() }  // often it is a link to somewhere else
    private static var copy: URL { Settings.folder.appendingPathComponent("claude-settings-before.json") }

    /// How many of them there are, quiet or not.
    static func count() -> Int { names().count }

    /// What they are called, so that you see which ones. Read at most every few seconds.
    private static func names() -> [String] {
        if let known, -known.at.timeIntervalSinceNow < 5 { return known.names }
        let names = ((try? String(contentsOf: file, encoding: .utf8)).map(found) ?? []).map { command -> String in
            let words = plain(command).split { " \"'".contains($0) }.map { ($0 as NSString).lastPathComponent }
            return words.first { has(name, $0) } ?? words.first ?? "?"
        }
        known = (.now, names)
        return names
    }
    nonisolated(unsafe) private static var known: (at: Date, names: [String])?

    static var note: String {
        let names = names(), some = Array(Set(names)).sorted().prefix(3).joined(separator: ", ")
        return names.isEmpty ? "For tools that ping when Claude Code is done. You have none" : "Only in this app: \(some)\(Set(names).count > 3 ? " and more" : "")"
    }

    /// Gives back whether something had to be changed. Only the text of those commands changes, and nothing else in the file.
    @discardableResult
    static func set(quiet: Bool) -> Bool {
        for _ in 0..<5 {
            guard let text = try? String(contentsOf: file, encoding: .utf8), let new = changed(text, quiet: quiet), new != text else { return false }
            if quiet, !FileManager.default.fileExists(atPath: copy.path) {  // it can hold keys, so only you may read it
                FileManager.default.createFile(atPath: copy.path, contents: Data(text.utf8), attributes: [.posixPermissions: 0o600])
            }
            let rights = (try? FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions]) ?? 0o600
            let next = file.deletingLastPathComponent().appendingPathComponent(".claude-voice-\(UUID().uuidString)")
            guard FileManager.default.createFile(atPath: next.path, contents: Data(new.utf8), attributes: [.posixPermissions: rights]) else { return false }
            // Somebody may have changed it just now. Then this one is not wanted any more, and it begins again.
            if (try? String(contentsOf: file, encoding: .utf8)) == text, (try? FileManager.default.replaceItemAt(file, withItemAt: next)) != nil { known = nil; return true }
            try? FileManager.default.removeItem(at: next)
        }
        return false
    }

    /// nil when the file is not as expected. Then it stays as it is.
    static func changed(_ text: String, quiet: Bool) -> String? {
        guard object(text) != nil else { return nil }
        let literal = try! NSRegularExpression(pattern: #""(?:[^"\\]|\\.)*""#)
        var new = text
        for match in literal.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
            guard let range = Range(match.range, in: text), let command = try? JSONSerialization.jsonObject(with: Data(text[range].utf8), options: .fragmentsAllowed) as? String else { continue }
            let old = plain(command), isQuiet = old != command, wanted = quiet && pings(old)  // looked at anew each time, because a script can change
            guard isQuiet != wanted, isHook(text, range) else { continue }
            guard let data = try? JSONSerialization.data(withJSONObject: wanted ? start + old + end : old, options: [.fragmentsAllowed, .withoutEscapingSlashes]) else { return nil }
            new.replaceSubrange(range, with: String(decoding: data, as: UTF8.self))
        }
        return object(new) == nil ? nil : new
    }

    /// The commands of hooks that ping, quiet or not.
    static func found(_ text: String) -> [String] { commands(text).filter { pings(plain($0)) } }

    private static func commands(_ text: String) -> [String] {
        guard let hooks = object(text)?["hooks"] as? [String: Any] else { return [] }
        return hooks.filter { events.contains($0.key) }.values.flatMap { $0 as? [[String: Any]] ?? [] }.flatMap { $0["hooks"] as? [[String: Any]] ?? [] }
            .filter { $0["args"] == nil }.compactMap { $0["command"] as? String }
    }

    /// Without the condition.
    private static func plain(_ command: String) -> String { command.hasPrefix(start) && command.hasSuffix(end) ? String(command.dropFirst(start.count).dropLast(end.count)) : command }

    /// This text is the command of a hook for one of the events, and not the same words somewhere else in the file.
    private static func isHook(_ text: String, _ range: Range<String.Index>) -> Bool {
        let mark = "claude-voice-\(UUID().uuidString)"
        return commands(text.replacingCharacters(in: range, with: "\"\(mark)\"")).contains(mark)
    }

    /// One single command that only pings. Whenever it could be more, it is left alone: a ping too many is better than a check too few.
    private static func pings(_ command: String) -> Bool {
        var text = command.replacingOccurrences(of: #"\s+#[^"']*$"#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces)  // a comment at the end
        text = text.replacingOccurrences(of: #"(\s*(>|2>|&>|>>)\s*(/dev/null|&1)|\s*\|\|\s*true|\s*&)+$"#, with: "", options: .regularExpression)
        guard !text.isEmpty, !text.contains("CLAUDE_VOICE"), !text.hasSuffix("\\"), !text.contains(where: { "|;<>`\n".contains($0) }), !text.contains("&&"), !text.contains("$("), !has(noName, text) else { return false }
        let words = text.split { " \"'".contains($0) }.map(String.init)
        guard let first = words.first else { return false }
        let program = (first as NSString).lastPathComponent
        if pingers.contains(program) || text == "tput bel" { return true }
        if program == "osascript", text.contains("-e") { return has(#"display notification|\bbeep\b"#, text) && !has("do shell script|tell app", text) }
        if program == "printf" || program == "echo" { return has(#"\\a|\\007"#, text) }
        if program == "touch" { return words.count == 2 && has(name, words[1]) }  // a sign for another program
        // A script. Its name has to say so, and it must not do more.
        guard let path = (runners.contains(program) ? words.dropFirst().first { !$0.hasPrefix("-") } : words[0]).map({ ($0.replacingOccurrences(of: "$HOME", with: NSHomeDirectory()) as NSString).expandingTildeInPath }),
              has(name, (path as NSString).lastPathComponent), let size = (try? FileManager.default.attributesOfItem(atPath: path))?[.size] as? Int, size < 60_000,
              let script = try? String(contentsOfFile: path, encoding: .utf8) else { return false }
        return !has(more, script)
    }
    private static func has(_ signs: String, _ text: String) -> Bool { text.range(of: signs, options: [.regularExpression, .caseInsensitive]) != nil }
    private static func object(_ text: String) -> [String: Any]? { try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any] }
}
