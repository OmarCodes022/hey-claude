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
    var onJob: () -> Void = {}  // it got something to do
    var lines: [String] { terminal.grid.lines }

    init(settings: Settings) {
        self.settings = settings
        terminal.onChange = { [weak self] in self?.look() }
        terminal.onEnd = { [weak self] in self?.ended() }
        transcript.onTalk = { [weak self] in self?.talks += 1; self?.onSaid($0, $1) }
        transcript.onJob = { [weak self] in if let self, told != .asked { onJob() } }
        transcript.onText = { [weak self] text in
            guard let self else { return }
            if told == .asked, Briefing.isReply(text) { (told, toldAt) = (.yes, .now) } else { onReport(text) }  // its "Ready" is not for you
        }
    }

    func start() {
        let known = settings.session
        let id = known ?? UUID().uuidString.lowercased()
        settings.session = id
        startedAt = Date()
        (state, told) = (State(), .no)
        transcript.follow(id)
        let words = [settings.claude, known == nil ? "--session-id" : "--resume", id, "--name", Briefing.name,
                     "--model", settings.model, "--effort", settings.effort, "--permission-mode", settings.permissions,
                     "--disallowedTools", "AskUserQuestion,EnterPlanMode",
                     "--settings", Permissions.hook(whileLocked: settings.whileLocked), "--append-system-prompt", Briefing.session]
        let command = words.map { "'" + $0.replacingOccurrences(of: "'", with: "'\\''") + "'" }.joined(separator: " ")
        if !terminal.run(command, in: settings.folder) { onProblem("Claude Code could not start") }
    }

    func stop() {
        isStopping = true
        terminal.stop()
    }

    /// The voice of the call only knows what stands in the chat, and maybe only the end of it. So tell it at the start, and
    /// again from time to time.
    private enum Told { case no, asked, yes }
    private var told = Told.no
    private var talks = 0
    private var toldAt = Date.distantPast

    private func brief() {
        guard state.isReady, !state.isWorking, !state.needsClick, state.talk == .off, told == .no || talks > 20 else { return }
        (told, talks, toldAt) = (.asked, 0, .now)
        type(Briefing.voice)
    }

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

    private var steady = Steady()
    private func look() {
        state = steady.settle(Self.read(terminal.grid.lines), after: state, at: ProcessInfo.processInfo.systemUptime)
        if steady.isWaiting { DispatchQueue.main.asyncAfter(deadline: .now() + Steady.moment / 2) { [weak self] in self?.look() } }
        if told == .asked, -toldAt.timeIntervalSinceNow > 30 { told = .yes }  // no answer came
        if told == .asked || told == .yes && -toldAt.timeIntervalSinceNow < 5 { state.isBusy = false }  // that is not work of yours
        brief()
    }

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
            if ["esc to cancel", "enter to confirm"].contains(where: line.lowercased().contains) { state.needsClick = true }
            if line.hasPrefix("❯") { state.isReady = true }
        }
        if state.needsClick { state.isReady = false }  // a list to choose from has the same mark
        return state
    }

    /// With new settings, in the same conversation.
    func restart() {
        terminal.stop()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.start() }
    }

    private func ended() {
        guard !isStopping else { return }
        if state.needsClick, settings.hasFullAccess { (settings.hasFullAccess, startedAt) = (false, .distantPast) }  // you said no to it
        state = State()
        failures = -startedAt.timeIntervalSinceNow < 20 ? failures + 1 : 0
        if failures == 1 { settings.session = nil }  // the old conversation may be gone, so begin a new one
        if failures > 3 { return onProblem("Claude Code keeps stopping") }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.start() }
    }
}
