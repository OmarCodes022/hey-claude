import Foundation

/// Collects what Claude Code asks permission for, so that you hear one question and give one answer.
@MainActor
final class Permissions {
    private(set) var waiting: [(id: Int, step: Step)] = []
    private var own: [Int: (Bool) -> Void] = [:]  // asked by this app
    /// Claude does not know of the question, so it cannot ask it.
    var isOwn: Bool { own.keys.contains { !onScreen.contains($0) } }
    private var onScreen: Set<Int> = []  // on the screen of Claude Code, so Claude does know
    var onOption: ([String], @escaping (String) -> Void) -> Void = { _, _ in }
    private var asking: Int?, askedBy: [Int: Int] = [:]  // the command that a question of this app belongs to
    private var allowed: Set<String> = []
    /// A yes covers more of the same, and not only exactly the same. Not with "Always".
    var isWide: () -> Bool = { true }
    /// The Mac is locked, and you do not want it to work then. Anybody could say yes.
    var isLocked: () -> Bool = { false }
    var onLocked: () -> Void = {}
    /// What goes to Claude. Gives back what he has to know with it.
    var onPrompt: (String) async -> String? = { _ in nil }
    private var timer: Timer?, firstAt = Date.distantPast
    private let server = HookServer()
    /// There is something to ask, or nothing anymore.
    var onChange: () -> Void = {}

    /// Has Claude Code ask us first. If nobody answers, it asks on its own screen.
    nonisolated static func hook(whileLocked: Bool, language: String = "en", barred: String? = nil) -> String {
        let command: [String: Any] = ["type": "command", "command": "'\(Bundle.main.executablePath!)' --hook", "timeout": 3_600]
        var hooks = ["PermissionRequest": [["matcher": "*", "hooks": [command]] as [String: Any]]]
        hooks["UserPromptSubmit"] = [["hooks": [["type": "command", "command": "'\(Bundle.main.executablePath!)' --hook", "timeout": 30] as [String: Any]]]]
        if let barred { hooks["PreToolUse"] = [["matcher": "Bash", "hooks": [["type": "command", "command": barred, "timeout": 5] as [String: Any]]]] }
        var settings: [String: Any] = ["hooks": hooks,
                                       "remoteControlAtStartup": false]  // or it shows up as one more session in the Claude app
        settings["language"] = Words.name(language).lowercased()
        settings["promptSuggestionEnabled"] = false  // a request after each answer, for a suggestion that nobody sees here
        settings["voiceRequestsWhileLocked"] = whileLocked  // said both ways, so that the switch here is what counts
        return String(decoding: try! JSONSerialization.data(withJSONObject: settings), as: UTF8.self)
    }

    func start() throws {
        server.onAsk = { [weak self] id, event in MainActor.assumeIsolated { self?.add(id, event) } }
        server.onGone = { [weak self] id in MainActor.assumeIsolated { self?.drop(id) } }
        try server.start()
    }

    /// What the question was about. Something that comes later is not covered by its answer, and gets a question of its own.
    private var asked: Set<Int> = []
    private var shown: [(id: Int, step: Step)] { waiting.filter { asked.contains($0.id) } }
    /// Other work runs beside this one. Then two questions can be about two different things, and a yes only counts for the one that was heard.
    var hasOthers: () -> Bool = { false }
    /// Gives back whether there is something new to ask.
    @discardableResult func beginAsking() -> Bool {
        let new = Set((hasOthers() ? Array(waiting.prefix(1)) : waiting).map(\.id))
        defer { asked = new }
        return new != asked || !hasOthers()
    }
    var question: Phrase { Step.question(for: shown.map(\.step)) }
    var details: String { shown.map(\.step.detail.text).joined(separator: "\n") }

    /// Your answer counts for all of them. A yes also covers more of the same until this work is done.
    func answer(_ yes: Bool) { finish(shown, yes) }
    /// Neither yes nor no, but words for Claude. Only for his own questions: a setting of this app needs a plain yes.
    func answer(inWords text: String) {
        let all = shown.filter { own[$0.id] == nil }, done = Set(all.map(\.id))
        waiting.removeAll { done.contains($0.id) }
        all.forEach { server.answer($0.id, HookServer.words + text) }
        if !all.isEmpty { onChange() }
    }
    /// When everything has to end.
    func refuseAll() { finish(waiting, false) }

    /// It was locked while a question waited.
    func lock() {
        guard isLocked(), !waiting.isEmpty else { return }
        let all = waiting, answers = own
        (waiting, own, askedBy) = ([], [:], [:])
        all.forEach { if let answer = answers[$0.id] { answer(false) } else { server.answer($0.id, HookServer.locked) } }
        onLocked()
        onChange()
    }

    private func finish(_ all: [(id: Int, step: Step)], _ yes: Bool) {
        if yes { allowed.formUnion(all.filter { !$0.step.isSerious }.map { isWide() ? $0.step.wide : $0.step.kind }) }
        let done = Set(all.map(\.id)), answers = own
        waiting.removeAll { done.contains($0.id) }
        done.forEach { (own[$0], askedBy[$0]) = (nil, nil) }
        all.forEach { if let answer = answers[$0.id] { answer(yes) } else { server.answer($0.id, yes) } }
        onChange()
    }

    func workEnded() { if waiting.isEmpty { allowed = [] } }

    private var lastOwn = 0
    /// A question of this app itself. Its yes covers nothing else.
    @discardableResult
    func ask(_ step: Step, isOnScreen: Bool = false, then answer: @escaping (Bool) -> Void) -> Int {
        lastOwn -= 1
        let id = lastOwn
        own[id] = answer
        askedBy[id] = asking
        if isOnScreen { onScreen.insert(id) }
        waiting.append((id, step))
        onChange()
        return id
    }

    /// The command that changes a setting, and nothing hidden behind it. The app itself asks where it has to.
    nonisolated static func isOption(_ command: String) -> Bool {
        let start = "'\(Bundle.main.executablePath!)' --settings"
        return command.hasPrefix(start) && command.dropFirst(start.count).range(of: #"^( +([\w.+~/-]+|'[^'\n]*'(\\''[^'\n]*')*|"[\w.+~/ ,:'-]*"))*( 2>&1)?$"#, options: .regularExpression) != nil
    }
    /// The same command, but with something more to it.
    nonisolated static func isAboutOptions(_ command: String) -> Bool { command.contains("\(Bundle.main.executablePath!)") && command.contains("--settings") }

    private func add(_ id: Int, _ event: [String: Any]) {
        if let words = event["option"] as? [String] {
            asking = id
            onOption(words) { [weak self] in self?.server.answer(id, $0) }
            return asking = nil
        }
        if let text = event["prompt"] as? String {
            Task { [server] in server.answer(id, await onPrompt(text) ?? "") }
            return
        }
        if event["tool_name"] as? String == "Bash", let input = event["tool_input"] as? [String: Any], Self.isOption(input["command"] as? String ?? "") { return server.answer(id, true) }
        let step = Step(tool: event["tool_name"] as? String ?? "", input: event["tool_input"] as? [String: Any] ?? [:])
        if step.isClickOnly { return server.answer(id, nil) }
        if !step.isSerious, allowed.contains(isWide() ? step.wide : step.kind) { return server.answer(id, true) }
        if isLocked() { onLocked(); return server.answer(id, HookServer.locked) }
        waiting.append((id, step))
        if waiting.count == 1 || timer?.isValid != true { firstAt = .now }
        timer?.invalidate()  // they often come in a row, but nobody waits for long
        timer = Timer.scheduledTimer(withTimeInterval: min(0.4, max(0, 1 + firstAt.timeIntervalSinceNow)), repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.onChange() }
        }
    }

    /// The command is gone, or was answered elsewhere. A late yes must not count for it.
    func drop(_ line: Int) {
        let id = askedBy.first { $0.value == line }?.key ?? line
        (askedBy[id], own[id]) = (nil, nil)
        guard waiting.contains(where: { $0.id == id }) else { return }
        waiting.removeAll { $0.id == id }
        onChange()
    }
}
