import Foundation

/// One step that needs a yes, in words made from the step itself and not from what Claude says about it.
struct Step {
    /// A yes to one covers others of its kind. Only what is known to be harmless has a wide one: all else is of its own kind, so that
    /// a yes covers exactly the same again.
    let kind: String
    /// The same for "If risky", which should ask as little as it can: the same program, the same tool, or any other file.
    let wide: String
    let title: Phrase  // a few words, to say
    let detail: Phrase  // everything, to read
    let isSerious: Bool  // asked every time, even the same again
    let isClickOnly: Bool  // Claude wants this one answered on its own screen

    private static let clickOnly = ["request_access", "request_full_control", "request_directory", "change_directory"]
    private static let twoWords: Set = ["git", "gh", "npm", "pnpm", "yarn", "docker", "brew", "make", "cargo", "aws"]
    /// These only look.
    private static let looking: Set = ["ls", "pwd", "head", "tail", "wc", "date", "which", "grep", "rg", "stat", "file", "git status", "git log", "git diff", "git show"]
    private static let reading: Set = ["get", "list", "search", "read", "find", "fetch", "view", "query", "lookup"]
    /// Hard to undo, or it leaves this Mac.
    private static let serious = #"\b(rm|rmdir|unlink|sudo|dd|mkfs\w*|erase\w*|rmtree|delete\w*|remove\w*|trash|destroy|pay|purchase|order|checkout|buy|transfer|force|reset|publish|deploy|push|terraform|merge|shred|truncate|kill\w*)\b"#

    /// One of this app itself.
    init(title: Phrase, detail: Phrase) {
        (kind, wide, self.title, self.detail, isSerious, isClickOnly) = ("own", "own", title, detail, true, false)
    }

    init(tool: String, input: [String: Any]) {
        let parts = tool.components(separatedBy: "__")
        let all = (try? JSONSerialization.data(withJSONObject: input, options: [.sortedKeys, .withoutEscapingSlashes]))
            .map { String(decoding: $0, as: UTF8.self) } ?? ""
        isClickOnly = Self.clickOnly.contains(parts.last!)
        if tool == "Bash" {
            let command = input["command"] as? String ?? ""
            detail = Phrase(said: command)
            if Permissions.isAboutOptions(command) { (kind, wide, title, isSerious) = ("own", "own", "change a setting of Hey Claude", true); return }
            let programs = Self.programs(in: command), isPlain = !command.contains { "&|;<>()$`\\\n".contains($0) }
            isSerious = Self.isSerious(command)
            kind = isPlain && programs.count == 1 && Self.looking.contains(programs[0]) ? "run \(programs[0])" : "run exactly \(command)"
            wide = isPlain && programs.count == 1 ? "run \(programs[0])" : kind  // behind a sign of the shell, anything can follow
            // The one that matters is named, wherever it stands.
            let worst = programs.first(where: Self.isSerious) ?? programs.first ?? "shell"
            let others: Phrase = programs.count < 2 ? "" : programs.count == 2 ? " with 1 other" : " with \(programs.count - 1) others"
            title = "run a \(worst) command\(others)\(isSerious && !Self.isSerious(worst) ? " that may be hard to undo" : "")"
        } else if let path = (input["file_path"] ?? input["notebook_path"]) as? String {
            let folder = (path as NSString).deletingLastPathComponent, isOwn = path.hasPrefix(Settings.folder.path)
            // Files that begin with a dot, or are in such a folder, decide what other programs do.
            isSerious = isOwn || (path as NSString).standardizingPath.contains("/.") || path.contains("/../") || path.contains("/Library/")
            (kind, wide, title, detail) = ("files in \(folder)", "files", isOwn ? "change the files of Hey Claude itself" : "change \((path as NSString).lastPathComponent)", Phrase(said: path))
        } else {
            let name = Self.words(parts.last!), place = parts.count == 3 ? parts[1].replacingOccurrences(of: "claude_ai_", with: "").replacingOccurrences(of: "_", with: " ") : ""
            let short = name.lowercased().hasPrefix(place.lowercased() + " ") ? String(name.dropFirst(place.count + 1)) : name
            isSerious = Self.isSerious(name) || (input["command"] ?? input["script"] ?? input["code"]).map { Self.isSerious("\($0)") } ?? false
            let onlyReads = !isSerious && short.lowercased().split(separator: " ").first.map { Self.reading.contains(String($0)) } ?? false
            (kind, wide, title, detail) = (onlyReads ? tool : "\(tool) \(all)", tool, place.isEmpty ? "use \(short)" : "use \(place) to \(short)", Phrase(said: "\(tool) \(all)"))
        }
    }

    private static func isSerious(_ text: String) -> Bool { text.range(of: serious, options: [.regularExpression, .caseInsensitive]) != nil }

    /// "deleteEvent" and "delete_event" are both "delete event".
    private static func words(_ name: String) -> String {
        name.replacingOccurrences(of: "([a-z0-9])([A-Z])", with: "$1 $2", options: .regularExpression).replacingOccurrences(of: "[_-]", with: " ", options: .regularExpression)
    }

    /// Every program that a command starts, without what is set for it before.
    private static func programs(in command: String) -> [String] {
        command.split { "&|;\n()`".contains($0) }.compactMap { part -> String? in
            var words = part.split(whereSeparator: \.isWhitespace).map(String.init)
            while let first = words.first, first == "$" || first == "exec" || first == "env" || first.range(of: #"^\w+="#, options: .regularExpression) != nil { words.removeFirst() }
            guard let program = words.first.map({ ($0 as NSString).lastPathComponent }), program.first?.isLetter == true else { return nil }
            guard twoWords.contains(program) else { return program }
            // "git -C folder push" is a push.
            var at = 1
            while at < words.count, words[at].hasPrefix("-") { at += ["-C", "-c", "--prefix", "--git-dir", "--work-tree", "-f"].contains(words[at]) ? 2 : 1 }
            return at < words.count ? "\(program) \(words[at])" : program
        }
    }

    /// One question for all of them. It must not end in an answer, and not contain the name that calls Claude.
    static func question(for steps: [Step]) -> Phrase {
        let titles = steps.map(\.title).reduce(into: [Phrase]()) { if !$0.contains($1) { $0.append($1) } }
        guard titles.count > 2 else { return "I need to \(titles.joined(by: " and ")). Is that fine?" }
        // What is hard to undo is never hidden behind "more things".
        let first = titles.filter { title in steps.contains { $0.title == title && $0.isSerious } }, all = first + titles.filter { !first.contains($0) }
        let named = max(2, min(4, first.count)), rest = all.count - named, more: Phrase = rest == 0 ? "" : rest == 1 ? ", and 1 more thing" : ", and \(rest) more things"
        return "I need to \(all[..<named].joined(by: ", "))\(more). Is that fine?"
    }
}
