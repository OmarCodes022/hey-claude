import Foundation

/// Collects what Claude Code asks permission for, so that you hear one question and give one answer.
@MainActor
final class Permissions {
    private(set) var waiting: [(id: Int, step: Step)] = []
    private var allowed: Set<String> = []
    private var timer: Timer?
    private let server = HookServer()
    /// There is something to ask, or nothing anymore.
    var onChange: () -> Void = {}

    /// Has Claude Code ask us first. If nobody answers, it asks on its own screen.
    nonisolated static func hook(whileLocked: Bool) -> String {
        let command: [String: Any] = ["type": "command", "command": "'\(Bundle.main.executablePath!)' --hook", "timeout": 3_600]
        var settings: [String: Any] = ["hooks": ["PermissionRequest": [["matcher": "*", "hooks": [command]] as [String: Any]]],
                                       "remoteControlAtStartup": false]  // or it shows up as one more session in the Claude app
        if whileLocked { settings["voiceRequestsWhileLocked"] = true }  // else it stays what it is in Claude Code
        return String(decoding: try! JSONSerialization.data(withJSONObject: settings), as: UTF8.self)
    }

    func start() throws {
        server.onAsk = { [weak self] id, event in MainActor.assumeIsolated { self?.add(id, event) } }
        server.onGone = { [weak self] id in MainActor.assumeIsolated { self?.drop(id) } }
        try server.start()
    }

    var question: String { Step.question(for: waiting.map(\.step)) }
    var details: String { waiting.map(\.step.detail).joined(separator: "\n") }

    /// Your answer counts for all of them. A yes also covers more of the same until this work is done.
    func answer(_ yes: Bool) {
        if yes { allowed.formUnion(waiting.filter { !$0.step.isSerious }.map(\.step.kind)) }
        waiting.forEach { server.answer($0.id, yes) }
        waiting = []
        onChange()
    }

    func workEnded() { if waiting.isEmpty { allowed = [] } }

    private func add(_ id: Int, _ event: [String: Any]) {
        let step = Step(tool: event["tool_name"] as? String ?? "", input: event["tool_input"] as? [String: Any] ?? [:])
        if step.isClickOnly { return server.answer(id, nil) }
        if !step.isSerious, allowed.contains(step.kind) { return server.answer(id, true) }
        waiting.append((id, step))
        timer?.invalidate()  // they often come in a row
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.onChange() }
        }
    }

    private func drop(_ id: Int) {
        guard waiting.contains(where: { $0.id == id }) else { return }
        waiting.removeAll { $0.id == id }
        onChange()
    }
}

/// One step that needs a yes, in words made from the step itself and not from what Claude says about it.
struct Step {
    let kind: String  // a yes to one covers others of its kind
    let title: String  // a few words, to say
    let detail: String  // everything, to read
    let isSerious: Bool  // asked every time
    let isClickOnly: Bool  // Claude wants this one answered on its own screen

    private static let serious = #"\b(rm|sudo|delete|remove|erase|trash|destroy|pay|purchase|buy|transfer|force|reset)\b|git push|pr merge"#
    private static let clickOnly = ["request_access", "request_full_control", "request_directory", "change_directory"]
    private static let twoWords: Set = ["git", "gh", "npm", "pnpm", "yarn", "docker", "brew", "make", "cargo", "aws"]

    init(tool: String, input: [String: Any]) {
        let parts = tool.components(separatedBy: "__"), name = parts.last!.replacingOccurrences(of: "_", with: " ")
        let all = (try? JSONSerialization.data(withJSONObject: input, options: [.sortedKeys, .withoutEscapingSlashes]))
            .map { String(decoding: $0, as: UTF8.self) } ?? ""
        isClickOnly = Self.clickOnly.contains(parts.last!)
        if tool == "Bash" {
            let command = input["command"] as? String ?? "", words = command.split { " \n\t".contains($0) }.map(String.init)
            let program = words.prefix(Self.twoWords.contains(words.first ?? "") ? 2 : 1).joined(separator: " ")
            isSerious = command.range(of: Self.serious, options: [.regularExpression, .caseInsensitive]) != nil
            (kind, title, detail) = ("run \(program)", "run a \(program) command", command)
        } else if let path = (input["file_path"] ?? input["notebook_path"]) as? String {
            isSerious = false
            (kind, title, detail) = ("files", "change \((path as NSString).lastPathComponent)", path)
        } else {
            let place = parts.count == 3 ? parts[1].replacingOccurrences(of: "claude_ai_", with: "").replacingOccurrences(of: "_", with: " ") : ""
            let short = name.lowercased().hasPrefix(place.lowercased() + " ") ? String(name.dropFirst(place.count + 1)) : name
            isSerious = name.range(of: Self.serious, options: [.regularExpression, .caseInsensitive]) != nil
            (kind, title, detail) = (tool, place.isEmpty ? "use \(short)" : "use \(place) to \(short)", "\(tool) \(all)")
        }
    }

    /// One question for all of them. It must not end in an answer, and not contain the name that calls Claude.
    static func question(for steps: [Step]) -> String {
        let titles = steps.map(\.title).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        guard titles.count > 2 else { return "I need to \(titles.joined(separator: " and ")). Is that fine?" }
        let rest = titles.count - 2
        return "I need to \(titles[0]), \(titles[1]), and \(rest) more thing\(rest == 1 ? "" : "s"). Is that fine?"
    }
}
