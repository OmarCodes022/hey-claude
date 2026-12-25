import Foundation

/// The one Claude that does everything, in a hidden terminal, and the voice call in it.
final class Session {
    struct State: Equatable {
        var talk = Flow.Talk.off
        var isMuted = false
        var isHidden = false  // the call goes on, but its line cannot be seen
        var isBusy = false
        var hasAgents = false  // working in the background
        var isWorking: Bool { isBusy || hasAgents }
        var needsClick = false  // a question on its screen that only you can answer
        var isReady = false
        var refusal: String?  // why there is no voice call, in the words of Claude Code
    }

    private let terminal = Terminal()
    private let transcript = Transcript()
    private let settings: Settings
    private(set) var state = State()
    private var startedAt = Date()
    private var failures = 0
    private var isStopping = false, couldRun = true
    var onSaid: (_ byClaude: Bool, _ text: String) -> Void = { _, _ in }
    private(set) var limit: String?  // of your plan, while it is reached
    private var wasCutByLimit = false
    var onLimit: () -> Bool = { false }  // whether you were waiting for something then
    var onOwnTurn: () -> Void = {}  // it works, but not for you
    var onReport: (String) -> Void = { _ in }  // what the session wrote
    var onProblem: (String) -> Void = { _ in }
    var onJob: () -> Void = {}  // it got something to do
    var onTurn: () -> Void = {}  // it finished an answer
    var onCut: () -> Void = {}  // it is not there any more, whatever it was doing
    var lines: [String] { terminal.grid.lines }

    init(settings: Settings) {
        self.settings = settings
        Task { @MainActor [weak self] in
            guard await ClaudeFolder.look(), let self else { return }
            if startedAt != .distantPast, let id = settings.session { transcript.follow(id) }  // it had begun with the usual one
            Notifiers.set(quiet: settings.quietsOthers)
        }
        terminal.onChange = { [weak self] in self?.look() }
        terminal.onEnd = { [weak self] in self?.ended() }
        transcript.onTalk = { [weak self] in self?.talks += 1; self?.onSaid($0, $1) }
        transcript.onJob = { [weak self] text in
            guard let self, told != .asked, !text.hasPrefix(Relay.mark) else { return }
            if text.hasPrefix("Your claude.ai usage"), !wasCutByLimit { return onOwnTurn() }  // it goes on by itself, but nobody waits for anything
            (hasJob, wasCutByLimit) = (true, false)
            onJob()
        }
        transcript.onLimit = { [weak self] in
            guard let self else { return }
            (limit, wasCutByLimit) = ($0, onLimit())
            onProblem($0)
        }
        transcript.onSize = { [weak self] in self?.tidy.size = $0 }
        transcript.onTurn = { [weak self] in self?.onTurn() }
        transcript.onText = { [weak self] text in
            guard let self else { return }
            limit = nil
            if Briefing.isReply(text), told == .asked || told == .yes && -toldAt.timeIntervalSinceNow < 180 { (told, toldAt) = (.yes, .now) } else { onReport(text) }  // its "Ready" is not for you
        }
    }

    func start() {
        terminal.stop()  // never two in the same conversation
        let known = settings.session
        let id = known ?? UUID().uuidString.lowercased()
        settings.session = id
        Notifiers.set(quiet: settings.quietsOthers)  // each time, because a new one may be there
        startedAt = Date()
        (state, told, typing, tidy) = (State(), .no, [], Tidy())
        transcript.follow(id)
        let words = [settings.isShownByScript && !settings.showsSession ? "claude" : settings.claude, known == nil ? "--session-id" : "--resume", id, "--name", Briefing.name,
                     "--model", settings.model, "--effort", settings.effort, "--permission-mode", settings.permissions,
                     "--disallowedTools", "AskUserQuestion,EnterPlanMode",
                     "--settings", Permissions.hook(whileLocked: settings.whileLocked, language: settings.language), "--append-system-prompt", Briefing.session(settings.call, key: settings.isPushToTalk ? settings.talkKey : nil, apps: settings.apps)]
            + (settings.showsSession && !settings.isShownByScript ? ["--remote-control", "Voice (hidden session)"] : [])
        let command = words.map { "'" + $0.replacingOccurrences(of: "'", with: "'\\''") + "'" }.joined(separator: " ")
        try? FileManager.default.createDirectory(atPath: settings.folder, withIntermediateDirectories: true)  // it may have been moved or deleted
        let runs = terminal.run(command, in: settings.folder)
        OtherApps.terminal = terminal.pid
        if runs { couldRun = true; return }
        if couldRun { onProblem("Claude cannot work in \(settings.folder). Is it on a drive that is not there?") }  // once
        couldRun = false
        start(in: 10)
    }

    func stop() {
        isStopping = true
        terminal.stop(waits: true)
    }

    /// The voice of the call only knows what stands in the chat, and maybe only the end of it. So tell it at the start, and
    /// again from time to time.
    private enum Told { case no, asked, yes }
    private var told = Told.no
    private var talks = 0, hasJob = false
    private var toldAt = Date.distantPast

    private func brief() {
        guard state.isReady, !state.isWorking, !state.needsClick, !tidy.isRunning, state.talk == .off, told == .no || talks > 20 else { return }
        (told, talks, toldAt, hasJob) = (.asked, 0, .now, false)
        type(Briefing.voice(Words.name(settings.language)))
    }

    /// Sums up a long conversation while nobody needs it, so that the next answer comes sooner. isQuiet: the app has nothing for it.
    var tidy = Tidy()
    func tidyUp(isQuiet: Bool) -> Bool {
        guard tidy.isDue(isQuiet: isQuiet && state.isReady && !state.isWorking && state.talk == .off && typing.isEmpty, at: uptime) else { return false }
        tidy.begin(at: uptime)
        type(Tidy.command)
        return true
    }

    // The call

    private var hasHungUp = false
    private var askedAt = 0.0, unwantedUntil = 0.0, hungUpAt = 0.0
    private var uptime: Double { ProcessInfo.processInfo.systemUptime }
    func startCall() {
        (hasHungUp, askedAt, unwantedUntil) = (false, uptime, 0)
        type("/voice call", for: Flow.patience)
    }

    /// Also one that was only just asked for: it is taken back, or ended as soon as it is there.
    func hangUp() {
        if state.talk == .off || state.talk == .connecting, uptime - askedAt < Flow.patience {
            forget("/voice call")
            unwantedUntil = uptime + Flow.patience
        }
        guard state.talk != .off else { return }
        (hasHungUp, hungUpAt) = (true, uptime)
        terminal.send("\u{18}h")
    }
    /// For Claude to read, and to tell you.
    func note(_ text: String) { type(text) }

    func setMuted(_ muted: Bool) {
        guard state.talk != .off, state.talk != .connecting, state.isMuted != muted else { return }
        terminal.send("\u{18}m")
        if state.isHidden { state.isMuted = muted }  // nothing will show it
    }

    /// Ends what the session is working on. Escape does not end background agents: that takes another key, twice.
    func stopWork() {
        if state.isBusy { terminal.send("\u{1B}") }
        guard state.hasAgents else { return }
        for wait in [0.3, 0.7] { DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [terminal] in terminal.send("\u{18}\u{0B}") } }
    }

    /// For the window that shows this terminal.
    func press(_ keys: String) { terminal.send(keys) }

    /// Answers a question on its screen as you would with the keys, and only as long as it is the very same one.
    func answer(_ question: ScreenQuestion, _ yes: Bool, tries: Int = 8) {
        guard tries > 0, ScreenQuestion(lines) == question else { return }
        guard yes else { return terminal.send("\u{1B}") }
        if question.isOnYes(lines) { return terminal.send("\r") }
        terminal.send("\u{1B}[B")
        after(0.25, startedAt) { $0.answer(question, yes, tries: tries - 1) }
    }

    /// One after the other, or two of them become one message. A list on the screen would take them for an answer, so they wait
    /// until it is gone. until: after that nobody wants it any more.
    private struct Line { let text: String, until: Date; var isTyped = false }
    private var typing: [Line] = []

    private func type(_ text: String, for seconds: Double = .infinity) {
        // A result can hold anything, and a key such as Return or Escape must not come from it.
        let text = String(String.UnicodeScalarView(text.unicodeScalars.map { $0.properties.generalCategory == .control ? " " : $0 }))
        typing.append(Line(text: text, until: .now + seconds))
        if typing.count == 1 { enter() }
    }

    /// Takes back what was not typed yet.
    func forget(_ text: String) { typing.removeAll { !$0.isTyped && $0.text == text } }

    private func enter() {
        let start = startedAt
        while let line = typing.first, line.until < .now { typing.removeFirst() }
        guard let line = typing.first else { return }
        guard !state.needsClick else { return after(0.3, start) { $0.enter() } }
        if tidy.isRunning, line.text != Tidy.command {
            tidy.stop()
            terminal.send("\u{1B}")
            return after(0.5, start) { $0.enter() }
        }
        typing[0].isTyped = true
        terminal.send(line.text)
        after(0.25, start) { session in
            if !Self.read(session.lines).needsClick { session.terminal.send("\r") }  // as it is right now
            session.confirm(line.text, tries: 12, start)
        }
    }

    /// On a busy Mac the key that sends it can get lost. Then the text still stands there, and the next one would join it.
    private func confirm(_ text: String, tries: Int, _ start: Date) {
        after(0.35, start) { session in
            if session.state.needsClick { return session.confirm(text, tries: tries, start) }
            let isUnsent = Self.isUnsent(text, session.lines), isStarting = !session.lines.contains { $0.hasPrefix("\u{276F}") }
            if tries > 0, isUnsent || isStarting {
                if isUnsent { session.terminal.send("\r") }
                return session.confirm(text, tries: tries - 1, start)
            }
            if isUnsent, let line = session.typing.first, line.until > .now {  // a long conversation can take a while until it takes keys
                session.terminal.send("\r")
                return session.after(1.5, start) { $0.confirm(text, tries: 0, start) }
            }
            if isUnsent { session.terminal.send("\u{15}") }  // too late for it, and the next one must not be added to it
            if !session.typing.isEmpty { session.typing.removeFirst() }
            session.enter()
        }
    }

    /// Only for as long as it is the same Claude.
    private func after(_ seconds: Double, _ start: Date, _ action: @escaping (Session) -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in if let self, startedAt == start { action(self) } }
    }

    /// Whether it still stands where one types. Claude Code shows long text there only as a mark.
    static func isUnsent(_ text: String, _ lines: [String]) -> Bool {
        guard let box = lines.last(where: { $0.hasPrefix("\u{276F}") })?.dropFirst().drop(while: \.isWhitespace) else { return false }
        return box.hasPrefix(text.prefix(20)) || text.count > 200 && box.contains("[Pasted text")
    }

    // What is on its screen

    private var steady = Steady(), looksAgain = false
    private func look() {
        state = steady.settle(Self.read(terminal.grid.lines), after: state, at: ProcessInfo.processInfo.systemUptime,
                              isCalling: !hasHungUp && OtherApps.isCalling)
        if steady.isWaiting, !looksAgain {
            looksAgain = true  // one at a time, however often the screen is drawn
            DispatchQueue.main.asyncAfter(deadline: .now() + Steady.moment / 2) { [weak self] in self?.looksAgain = false; self?.look() }
        }
        if state.talk == .listening { askedAt = 0 }
        if state.talk != .off, uptime < unwantedUntil, uptime - hungUpAt > 0.7 { hangUp() }
        if told == .asked, -toldAt.timeIntervalSinceNow > 30 { told = .yes }  // no answer came
        if tidy.hasEnded(isBusy: state.isBusy, at: uptime) { told = .no }  // the voice only knows what stands in the chat
        if tidy.isRunning { state.isBusy = false }
        if told == .asked || told == .yes && !hasJob && -toldAt.timeIntervalSinceNow < 5 { state.isBusy = false }  // that is not work of yours
        brief()
    }

    private static let agent = #"^ +[^ ] .+ \d+s · ↓ .+ tokens"#, ended = #" (stopped|done|failed|completed|killed) · "#

    /// What Claude writes can have the same words. So only the end of the screen counts, and only in the form that Claude Code has.
    private static let list = #"(^|· |\()(esc to cancel|enter to (confirm|select))($|[ ,)])"#, busy = #"(· |\()esc to interrupt"#, bottom = 24

    static func read(_ all: [String]) -> State {
        var state = State()
        let last = all.lastIndex { $0.contains { $0 != " " } } ?? 0
        for (at, line) in all.enumerated() {
            guard at > last - bottom else { continue }
            let plain = line.trimmingCharacters(in: CharacterSet(charactersIn: " \u{2502}")).lowercased()
            if line.contains("Call") && line.contains("ctrl+x h") || plain.hasSuffix("call · connecting…") || plain.hasSuffix("call · connecting") {
                state.isMuted = line.contains("Call muted")
                state.talk = line.contains("· connecting") ? .connecting : line.contains("· speaking") ? .speaking
                    : line.contains("· thinking") ? .thinking : .listening
            }
            if plain.range(of: busy, options: .regularExpression) != nil { state.isBusy = true }
            if line.range(of: agent, options: .regularExpression) != nil, line.range(of: ended, options: .regularExpression) == nil { state.hasAgents = true }
            if plain.range(of: list, options: .regularExpression) != nil, !plain.hasSuffix(".") { state.needsClick = true }
            if line.hasPrefix("❯") { state.isReady = true }
            if let start = line.range(of: "Voice calls (are|need)|Couldn.t reach the voice service", options: .regularExpression) { state.refusal = line[start.lowerBound...].trimmingCharacters(in: .whitespaces) }
        }
        if state.needsClick { state.isReady = false }  // a list to choose from has the same mark
        return state
    }

    /// Without what it remembers from earlier talks.
    func startFresh() {
        settings.session = nil
        restart()
    }

    /// With new settings, in the same conversation.
    func restart() {
        terminal.stop()
        onCut()
        (hasGivenUp, failures) = (false, 0)
        (state, typing, startedAt) = (State(), [], Date())  // of the one before, nothing counts any more
        start(in: 1.5)
    }

    /// Only the last one counts, when several changes come in a row.
    private func start(in seconds: Double) {
        starts += 1
        let mine = starts
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in if let self, starts == mine, !isStopping { start() } }
    }
    private var starts = 0

    /// It failed too often. Nothing but you starts it again.
    private(set) var hasGivenUp = false
    func retry() {
        guard hasGivenUp else { return }
        (hasGivenUp, failures) = (false, 0)
        start()
    }

    private func ended() {
        guard !isStopping else { return }
        if state.needsClick, settings.hasFullAccess { (settings.hasFullAccess, startedAt) = (false, .distantPast) }  // you said no to it
        onCut()
        state = State()
        failures = -startedAt.timeIntervalSinceNow < 20 ? failures + 1 : 0
        let isGone = lines.contains { $0.contains("No conversation found") }  // it is only kept once something was said in it
        if failures == 3 || isGone { settings.session = nil }  // the old conversation is gone or damaged, so begin a new one
        if isGone { failures = 0 }
        if failures > 3 {
            hasGivenUp = true
            return onProblem("Claude Code keeps stopping. \(settings.howToCall) to try it again")
        }
        start(in: 1)
    }
}
