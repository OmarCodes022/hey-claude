import Foundation

/// The one Claude that does everything, in a hidden terminal, and the voice call in it.
final class Session {
    enum Step { case none, begins, command, tool }  // begins: a command whose key is not there yet
    struct State: Equatable {
        var talk = Flow.Talk.off
        var isMuted = false
        var isHidden = false  // the call goes on, but its line cannot be seen
        var isBusy = false
        var hasAgents = false  // helpers at work behind
        var isWorking: Bool { isBusy }  // on what is in front. What runs behind ends alone, see Behind
        var step = Step.none  // what runs, and could go on behind
        var holdsUp = false  // and a typed request waits for it. One from the call has no such mark, see letIn
        var needsClick = false  // a question on its screen that only you can answer
        var isReady = false
        var refusal: String?  // why there is no voice call, in the words of Claude Code
        var needsLogin = false  // that is why
    }

    private let terminal = Terminal()
    private let transcript = Transcript()
    private let settings: Settings
    private(set) var state = State()
    private(set) var startedAt = Date()
    private var failures = 0
    private var isStopping = false, couldRun = true, knowsSnapshot = true
    var onSaid: (_ byClaude: Bool, _ text: String) -> Void = { _, _ in }
    private(set) var limit: String?  // of your plan, while it is reached
    private var wasCutByLimit = false
    private var answersNote = false
    private var limitAt = Date.distantPast, planListAt = 0.0, letInAt = 0.0, waitsSpoken = false, early = Early()
    /// Then a call would only be cut off in the middle of a sentence. After ten minutes it is worth a try: you may have got more.
    var limitNow: String? { -limitAt.timeIntervalSinceNow < 600 ? limit : nil }
    var onLimit: (String) -> Bool = { _ in false }  // whether you were waiting for something then
    var onLater: () -> Void = {}
    var onBegan: (_ id: String, _ title: String?) -> Void = { _, _ in }, onEnded: (_ id: String, _ end: Behind.End) -> Void = { _, _ in }
    var onJoined: () -> Void = {}  // and now he is at both
    var onWaits: (String) -> Void = { _ in }  // a request came while he may be at another one
    var onOwnTurn: () -> Void = {}  // it works, but not for you
    var onDoing: (String) -> Void = { _ in }
    var onStep: (String) -> Void = { _ in }  // how he calls it himself, when his tool has room for that
    var doneItself: String?  // a simple wish that the app has done, on its way to Claude
    var onEcho: () -> Void = {}  // it got something that was meant for the app
    var onReport: (String) -> Void = { _ in }  // what the session wrote
    var onProblem: (String) -> Void = { _ in }
    var onJob: (String) -> Void = { _ in }  // it got something to do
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
        transcript.onTalk = { [weak self] in self?.talks += 1; if $0 || self?.early.take($1) != true { self?.onSaid($0, $1) } }
        transcript.onStep = { [weak self] in
            self?.onDoing(Doing.words($0, $1))
            if let name = $1["description"] as? String { self?.onStep(name) }
        }
        transcript.onAside = { [weak self] in
            switch $0 {
            case .began(let id, let title): self?.onBegan(id, title)
            case .ended(let id, let end): self?.onEnded(id, end)
            case .waits(let text): self?.waitsSpoken = Command(text) == nil; self?.onWaits(text)
            case .asked(let text): self?.waitsSpoken = false; self?.onJoined(); self?.took(text)
            }
        }
        transcript.onJob = { [weak self] in self?.waitsSpoken = false; self?.took($0) }
        transcript.onLater = { [weak self] in self?.onLater() }
        transcript.onLimit = { [weak self] in
            guard let self else { return }
            (limit, limitAt, wasCutByLimit) = ($0, .now, onLimit($0))
        }
        transcript.onSize = { [weak self] in self?.tidy.size = $0 }
        transcript.onTurn = { [weak self] in self?.waitsSpoken = false; self?.onTurn() }
        transcript.onText = { [weak self] text in
            guard let self else { return }
            limit = nil
            if answersNote { return answersNote = false }  // only said again for the voice, so it is no result. What comes after it can be one
            if Briefing.isReply(text), told == .asked || told == .yes && -toldAt.timeIntervalSinceNow < 180 { (told, toldAt) = (.yes, .now) } else { onReport(text) }  // its "Ready" is not for you
        }
    }

    private(set) var problem: String?
    /// It usually takes a second or two. A new version may look different, so that the app cannot read it.
    var isSlow: Bool { !state.isReady && startedAt != .distantPast && -startedAt.timeIntervalSinceNow > 25 }
    func start() {
        wasRefused = false
        terminal.stop()  // never two in the same conversation
        let known = settings.session
        let id = known ?? UUID().uuidString.lowercased()
        settings.session = id
        Notifiers.set(quiet: settings.quietsOthers)  // each time, because a new one may be there
        startedAt = Date()
        (state, told, typing, tidy, waitsSpoken, early) = (State(), .no, [], Tidy(), false, Early())
        transcript.follow(id)
        let words = [settings.isShownByScript && !settings.showsSession ? "claude" : settings.claude, known == nil ? "--session-id" : "--resume", id, "--name", Briefing.name,
                     "--model", settings.model, "--effort", settings.effort, "--permission-mode", settings.permissions,
                     "--disallowedTools", "AskUserQuestion,EnterPlanMode",
                     ] + (knowsSnapshot ? ["--system-prompt-snapshot", "off"] : []) + [  // or an old conversation keeps its old instructions
                     "--settings", Permissions.hook(whileLocked: settings.whileLocked, language: settings.language, barred: Hands.barred(asksNever: settings.hasFullAccess)), "--append-system-prompt", Briefing.session(settings.call, key: settings.isPushToTalk ? settings.talkKey : nil, apps: settings.apps, ways: Ways.all, asksNever: settings.hasFullAccess, hasHands: Hands.isThere, used: Used.apps(), learned: Ways.learned, lacks: Permit.allCases.filter { $0.state == .off }.map(\.rawValue), plainBrowser: settings.usesBrowser && Reach.hasExtension == true ? nil : Reach.plainBrowser)]
            + Hands.arguments(asksNever: settings.hasFullAccess)
            + [settings.usesBrowser && Reach.hasExtension == true ? "--chrome" : "--no-chrome"]  // without the extension it would only ask about it
            + (settings.showsSession && !settings.isShownByScript ? ["--remote-control", "Voice (hidden session)"] : [])
        let command = words.map { "'" + $0.replacingOccurrences(of: "'", with: "'\\''") + "'" }.joined(separator: " ")
        try? FileManager.default.createDirectory(atPath: settings.folder, withIntermediateDirectories: true)  // it may have been moved or deleted
        let runs = terminal.run(command, in: settings.folder)
        OtherApps.terminal = terminal.pid
        problem = runs ? nil : "Claude cannot work in \(settings.folder). Is it on a drive that is not there?"
        if runs { couldRun = true; return }
        if couldRun { onProblem("Claude cannot work in \(settings.folder). Is it on a drive that is not there?") }  // once
        couldRun = false
        start(in: 10)
    }

    /// A request, or a note of the app, has reached him.
    private func took(_ text: String) {
        if text.contains(Relay.mark) { return answersNote = Relay.isToSay(text) }
        answersNote = false
        guard told != .asked else { return }
        if Command(text) != nil || text == doneItself { doneItself = nil; return onEcho() }  // the call hands it on as well, but the app has already done it
        if text.hasPrefix("Your claude.ai usage"), !wasCutByLimit { return onOwnTurn() }  // it goes on by itself, but nobody waits for anything
        (hasJob, wasCutByLimit) = (true, false)
        onJob(text)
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

    /// The call is ready to be opened: Claude waits, and its voice has been told how to talk.
    var canCall: Bool { state.isReady && !state.isWorking && !state.needsClick && !tidy.isRunning && state.talk == .off && told == .yes && typing.isEmpty }
    /// Both only work without a call.
    var needsBreak: Bool { talks > 20 || tidy.isLong && tidy.mayBegin(at: uptime) }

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

    private(set) var hasHungUp = false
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
        guard state.talk != .off || OtherApps.isCalling else { return }  // also when its line cannot be read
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

    /// Ends what he does in front. all: the helpers behind too, which takes another key, twice. Calls and commands behind know no key: he ends those himself.
    func stopWork(all: Bool = false) {
        if state.isBusy { terminal.send("\u{1B}") }
        guard all, state.hasAgents else { return }
        for wait in [0.3, 0.7] { DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [terminal] in terminal.send("\u{18}\u{0B}") } }
    }

    /// For the window that shows this terminal.
    func press(_ keys: String) { terminal.send(keys) }

    /// Answers a question on its screen as you would with the keys, and only as long as it is the very same one.
    func answer(_ question: ScreenQuestion, _ yes: Bool, tries: Int = 8) {
        guard tries > 0, ScreenQuestion(lines) == question else { return }
        guard yes else {
            terminal.send("\u{1B}")
            return after(0.5, startedAt) { $0.answer(question, false, tries: tries - 1) }  // it does not always take the first one
        }
        if question.isOnYes(lines) { return terminal.send("\r") }
        terminal.send("\u{1B}[B")
        after(0.25, startedAt) { $0.answer(question, yes, tries: tries - 1) }
    }

    /// Your own words, as if you had typed them.
    func say(_ text: String) { type(text) }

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
        finish(line.text, looks: 12, start)
    }

    /// Return comes as soon as the text stands there, and after a quarter of a second in any case.
    private func finish(_ text: String, looks: Int, _ start: Date) {
        after(0.02, start) { session in
            guard looks == 0 || Self.isUnsent(text, session.lines) else { return session.finish(text, looks: looks - 1, start) }
            if !Self.read(session.lines).needsClick { session.terminal.send("\r") }  // as it is right now
            session.confirm(text, tries: 12, start)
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
    func after(_ seconds: Double, _ start: Date, _ action: @escaping (Session) -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in if let self, startedAt == start { action(self) } }
    }

    /// Whether it still stands where one types. Claude Code shows long text there only as a mark.
    static func isUnsent(_ text: String, _ lines: [String]) -> Bool {
        guard let box = lines.last(where: { $0.hasPrefix("\u{276F}") })?.dropFirst().drop(while: \.isWhitespace) else { return false }
        return box.hasPrefix(text.prefix(20)) || text.count > 200 && box.contains("[Pasted text")
    }

    // What is on its screen

    private var steady = Steady(), looksAgain = false, warned = false  // the last question was whether it may never ask
    private func look() {
        state = steady.settle(Self.read(terminal.grid.lines), after: state, at: ProcessInfo.processInfo.systemUptime,
                              isCalling: !hasHungUp && OtherApps.isCalling)
        if steady.isWaiting, !looksAgain {
            looksAgain = true  // one at a time, however often the screen is drawn
            DispatchQueue.main.asyncAfter(deadline: .now() + Steady.moment / 2) { [weak self] in self?.looksAgain = false; self?.look() }
        }
        for text in early.look(lines, state, at: uptime) { onSaid(false, text) }
        letIn()
        if state.needsClick, limit != nil, Self.isAboutPlan(lines) { closePlanList() }
        if state.talk == .listening { askedAt = 0 }
        if state.talk != .off, uptime < unwantedUntil, uptime - hungUpAt > 0.7 { hangUp() }
        if told == .asked, -toldAt.timeIntervalSinceNow > 30 { told = .yes }  // no answer came
        if state.needsClick { warned = ScreenQuestion(lines)?.isWarning ?? warned } else if state.isReady { warned = false }
        if tidy.hasEnded(isBusy: state.isBusy, at: uptime) { told = .no }  // the voice only knows what stands in the chat
        if tidy.isRunning { state.isBusy = false }
        if told == .asked || told == .yes && !hasJob && -toldAt.timeIntervalSinceNow < 5 { state.isBusy = false }  // that is not work of yours
        brief()
    }

    /// The step that runs goes on behind, unharmed, and he takes the request that waits. "Send now" only moves it for something typed. For words from
    /// the call there is another key, but only for commands. For a tool the app types a line of its own, and then the first key works.
    private func letIn() {
        guard !state.needsClick, uptime - letInAt > 2, state.holdsUp || waitsSpoken && state.step != .none else { return }
        letInAt = uptime
        if state.holdsUp { return terminal.send("\u{18}\u{13}") }
        if state.step == .command { return terminal.send("\u{02}") }
        guard state.step == .tool else { return letInAt = 0 }
        waitsSpoken = false  // one line is enough
        note(Relay.makesRoom)
    }

    /// With an empty plan, Claude Code shows a list of what you can do, like buying more. Nobody asked for it, and it blocks the
    /// session. So it is closed, as with Escape on the keyboard: nothing is chosen.
    static func isAboutPlan(_ all: [String]) -> Bool {
        ScreenQuestion(all) == nil && all.filter { $0.contains { $0 != " " } }.suffix(bottom).contains { $0.range(of: #"\b(usage|plan|limit)\b"#, options: [.regularExpression, .caseInsensitive]) != nil }
    }
    private func closePlanList() {
        state.needsClick = false
        guard uptime - planListAt > 1 else { return }
        planListAt = uptime
        terminal.send("\u{1B}")
    }

    private static let agent = #"^ +[^ ] .+ \d+s · [↑↓] .+ tokens"#, ended = #" (stopped|done|failed|completed|killed) · "#

    /// What Claude writes can have the same words. So only the end of the screen counts, and only in the form that Claude Code has.
    private static let list = #"(^|· |\()(esc to cancel|enter to (confirm|select|continue))($|[ ,)])"#, busy = #"(· |\()esc to interrupt"#, bottom = 24

    /// Why there is no call, in the words of Claude Code. With the first, signing in again helps. They begin their line, so that it is not something he wrote.
    private static let begin = #"^[\s\x{23BF}]*(Call ended\. )?"#
    private static let noLogin = begin + #"(Your login has expired|Voice calls need a (login|Claude\.ai account)|Voice mode needs a claude)"#
    private static let noCall = begin + #"(Voice calls couldn.t|Voice mode (is|are|needs?)|Couldn.t (start the call|add voice calls|renew your login|save your renewed login|open the microphone)|The voice service is busy|This network blocks|Update Claude Code to make voice calls|No (microphone|speaker) found|Claude Code can.t use (the|a) microphone)"#

    /// While he only writes there is no step to move, and the key would cut him off.
    private static let step = #"^[^ ] (Calling|Running) .*…|^ +⎿ +Running…"#, command = #"^ +\(ctrl\+b to run in background\)"#, queued = #"^ +⎿ +Queued · ctrl\+x ctrl\+s to send now"#

    static func read(_ all: [String]) -> State {
        var state = State(), waits = false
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
            if line.range(of: step, options: .regularExpression) != nil, state.step == .none { state.step = line.contains("\u{23BF}") ? .begins : .tool }
            if line.range(of: command, options: .regularExpression) != nil { state.step = .command }
            if line.range(of: queued, options: .regularExpression) != nil { waits = true }
            if line.range(of: agent, options: .regularExpression) != nil, line.range(of: ended, options: .regularExpression) == nil { state.hasAgents = true }
            if plain.range(of: list, options: .regularExpression) != nil, !plain.hasSuffix(".") { state.needsClick = true }
            if line.hasPrefix("❯") { state.isReady = true }
            if plain.hasPrefix("❯ /voice call") { (state.refusal, state.needsLogin) = (nil, false) }  // what stands above is about the call before
            if line.range(of: "/voice needs a Claude subscription|connect the call with your login", options: .regularExpression) != nil || line.range(of: noLogin, options: .regularExpression) != nil { state.needsLogin = true }
            if let start = line.range(of: "Voice calls (are|need)|Couldn.t reach the voice service", options: .regularExpression)?.lowerBound
                ?? line.range(of: noCall, options: .regularExpression).flatMap({ _ in line.range(of: begin, options: .regularExpression)?.upperBound }) { state.refusal = line[start...].trimmingCharacters(in: .whitespaces) }
        }
        // The first time Claude Code runs, it shows some pages before its prompt. The last of them only wants Return, and that is its last line.
        if !state.isReady, all.last(where: { $0.contains { $0 != " " } })?.trimmingCharacters(in: CharacterSet(charactersIn: " .\u{2026}")).lowercased() == "press enter to continue" { state.needsClick = true }
        if state.needsClick { state.isReady = false }  // a list to choose from has the same mark
        if !state.isBusy { state.step = .none }
        state.holdsUp = state.step != .none && waits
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

    /// In the setup: you said no to its question about the folder. Asking again and again would be no choice.
    private(set) var wasRefused = false
    func askAgain() { if wasRefused { wasRefused = false; start() } }

    /// It failed too often. Nothing but you starts it again.
    private(set) var hasGivenUp = false
    func retry() {
        guard hasGivenUp else { return }
        (hasGivenUp, failures) = (false, 0)
        start()
    }

    /// It failed three times. If Claude Code itself works, the old conversation is damaged, and a new one begins. If not, it is kept.
    private func checkConversation() {
        Task { @MainActor [weak self] in
            let works = await Checks.shell(Terminal.inPlaces("claude --version"), seconds: 10).contains("Claude Code")
            guard let self, failures == 3 else { return }
            if works { settings.session = nil }
            start(in: 1)
        }
    }

    private func ended() {
        guard !isStopping else { return }
        if warned, settings.hasFullAccess { (settings.hasFullAccess, startedAt) = (false, .distantPast) }  // you said no to it
        let isNo = !settings.isSetUp && lines.contains { $0.lowercased().contains("trust") } && Self.read(lines).needsClick
        onCut()
        state = State()
        if isNo { return wasRefused = true }
        failures = -startedAt.timeIntervalSinceNow < 20 ? failures + 1 : 0
        if knowsSnapshot, lines.contains(where: { $0.contains("unknown option") }) { knowsSnapshot = false; failures = 0; return start(in: 0.1) }  // an older Claude Code
        let isGone = lines.contains { $0.contains("No conversation found") }  // it is only kept once something was said in it
        if isGone { settings.session = nil }  // it is only kept once something was said in it
        if failures == 3 { return checkConversation() }
        if isGone { failures = 0 }
        if failures > 3 {
            hasGivenUp = true
            return onProblem("Claude Code keeps stopping. \(settings.howToCall) to try it again")
        }
        start(in: 1)
    }
}
