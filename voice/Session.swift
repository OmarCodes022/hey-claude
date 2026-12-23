import Foundation

/// The one Claude that does everything, in a hidden terminal, and the voice call in it.
final class Session {
    struct State: Equatable {
        var talk = Flow.Talk.off
        var isMuted = false
        var isBusy = false
        var hasAgents = false  // working in the background
        var isWorking: Bool { isBusy || hasAgents }
        var needsClick = false  // a question on its screen that only you can answer
        var isReady = false
    }

    private let terminal = Terminal()
    private let transcript = Transcript()
    private let settings: Settings
    private(set) var state = State()
    private var startedAt = Date()
    private var failures = 0
    private var isStopping = false
    var onSaid: (_ byClaude: Bool, _ text: String) -> Void = { _, _ in }
    var onReport: (String) -> Void = { _ in }  // what the session wrote
    var onProblem: (String) -> Void = { _ in }
    var lines: [String] { terminal.grid.lines }

    init(settings: Settings) {
        self.settings = settings
        terminal.onChange = { [weak self] in self?.look() }
        terminal.onEnd = { [weak self] in self?.ended() }
        transcript.onTalk = { [weak self] in self?.onSaid($0, $1) }
        transcript.onText = { [weak self] in self?.onReport($0) }
    }

    func start() {
        let known = settings.session
        let id = known ?? UUID().uuidString.lowercased()
        settings.session = id
        startedAt = Date()
        state = State()
        transcript.follow(id)
        let words = [settings.claude, known == nil ? "--session-id" : "--resume", id, "--name", "Claude Voice",
                     "--model", settings.model, "--effort", settings.effort, "--permission-mode", settings.permissions,
                     "--disallowedTools", "AskUserQuestion,EnterPlanMode",
                     "--settings", Permissions.hook, "--append-system-prompt", Self.manner]
        let command = words.map { "'" + $0.replacingOccurrences(of: "'", with: "'\\''") + "'" }.joined(separator: " ")
        if !terminal.run(command, in: settings.folder) { onProblem("Claude Code could not start") }
    }

    func stop() {
        isStopping = true
        terminal.stop()
    }

    static let manner = """
        You are the user's hands-free assistant on their Mac. They talk with you in a voice call, and usually do not look at \
        the screen. You can do whatever they could do here themselves: their accounts, apps, browser, files, the web, and \
        their other Claude sessions. Choose the way that works best.
        - Your reports are passed on out loud, so keep them short: what is done, what is not, and what you need from them.
        - Work that takes longer than a few seconds goes to background agents, so that you stay free for the next request.
        - What they ask for is allowed. Do not ask again, and do not add to it.
        - Names may be misheard. Match them with what exists.
        """

    // The call

    func startCall() { type("/voice call") }
    func hangUp() { if state.talk != .off { terminal.send("\u{18}h") } }

    func setMuted(_ muted: Bool) {
        guard state.talk != .off, state.talk != .connecting, state.isMuted != muted else { return }
        terminal.send("\u{18}m")
    }

    /// Ends what the session is working on. Escape does not end background agents: that takes another key, twice.
    func stopWork() {
        if state.isBusy { terminal.send("\u{1B}") }
        guard state.hasAgents else { return }
        for wait in [0.3, 0.7] { DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [terminal] in terminal.send("\u{18}\u{0B}") } }
    }

    /// For the window that shows this terminal.
    func press(_ keys: String) { terminal.send(keys) }

    private func type(_ text: String) {
        terminal.send(text)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [terminal] in terminal.send("\r") }
    }

    // What is on its screen

    private func look() { state = Self.read(terminal.grid.lines) }

    private static let agent = #"^ +[^ ] .+ \d+s · ↓ .+ tokens"#, ended = #" (stopped|done|failed|completed|killed) · "#

    static func read(_ lines: [String]) -> State {
        var state = State()
        for line in lines {
            if line.contains("ctrl+x h") || line.contains("Call · connecting") {
                state.isMuted = line.contains("Call muted")
                state.talk = line.contains("· connecting") ? .connecting : line.contains("· speaking") ? .speaking
                    : line.contains("· thinking") ? .thinking : .listening
            }
            if line.contains("esc to interrupt") { state.isBusy = true }
            if line.range(of: agent, options: .regularExpression) != nil, line.range(of: ended, options: .regularExpression) == nil { state.hasAgents = true }
            if line.lowercased().contains("esc to cancel") { state.needsClick = true }
            if line.hasPrefix("❯") { state.isReady = true }
        }
        return state
    }

    private func ended() {
        guard !isStopping else { return }
        state = State()
        failures = -startedAt.timeIntervalSinceNow < 20 ? failures + 1 : 0
        if failures == 1 { settings.session = nil }  // the old conversation may be gone, so begin a new one
        if failures > 3 { return onProblem("Claude Code keeps stopping") }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.start() }
    }
}
