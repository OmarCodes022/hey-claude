import AppKit

/// Joins the parts. Flow decides when to listen, Claude does everything else.
@MainActor
final class Controller: NSObject, NSApplicationDelegate {
    private let settings = Settings()
    private lazy var session = Session(settings: settings)
    private lazy var microphone = Microphone(net: settings.wakeSound)
    private lazy var window = ClaudeWindow(session: session)
    private lazy var menuBar = MenuBar(listen: { [weak self] in self?.called() }, showClaude: { [weak self] in self?.window.show() })
    private lazy var keys = HotKeys { [weak self] key in
        MainActor.assumeIsolated { key == .talk ? self?.called() : self?.press(key == .stop ? .stop : .dismiss) }
    }
    private let listener = Listener()
    private let permissions = Permissions()
    private let popup = Popup()

    private var flow = Flow()
    private let silencer = Silencer()
    private var said = ""  // the last thing Claude said
    private var saidAt = Date.distantPast
    private var report = ""  // the last thing the session wrote
    private var note: String?
    private var spokeAt = Date.distantPast
    private var quietAt = Date.distantPast  // the last moment nobody spoke
    private var clickSince: Date?
    private var clickShown = false
    private var recordedAt = Date.distantPast
    private var wasBusy = false
    private var now: Double { ProcessInfo.processInfo.systemUptime }

    func applicationDidFinishLaunching(_: Notification) {
        do { try permissions.start() } catch { log("already running"); return NSApp.terminate(nil) }
        permissions.onChange = { [weak self] in self?.askPermission() }
        popup.press = { [weak self] in self?.press($0) }
        popup.talk = { [weak self] in self?.log("clicked"); self?.called() }
        session.onSaid = { [weak self] byClaude, text in MainActor.assumeIsolated { self?.heard(byClaude, text) } }
        session.onReport = { [weak self] text in MainActor.assumeIsolated { self?.report = text } }
        session.onProblem = { [weak self] text in MainActor.assumeIsolated { self?.tell(text) } }
        microphone.onCall = { [weak self] in MainActor.assumeIsolated { self?.nameHeard() } }
        microphone.onLevel = { [weak self] level in MainActor.assumeIsolated { self?.popup.trail.hear(Double(level)) } }
        microphone.onSound = { [weak self] sound in DispatchQueue.main.async { MainActor.assumeIsolated { self?.listener.hear(sound) } } }
        session.start()
        menuBar.isPaused = false
        useSettings()
        keys.set(.talk, on: true)
        repeating(0.05) { $0.tick() }
        repeating(1) { controller in
            if controller.settings.reload() { controller.useSettings() }
            OtherApps.look()
            controller.microphone.playback.follow()
            controller.microphone.check()
            controller.checkOtherApps()
            controller.checkSpeaker()
        }
        Task {
            if await !microphone.start() { tell("Turn on the microphone for Claude Voice in System Settings") }
            if !microphone.hasNet { tell("There is no trained name yet. Use the shortcut") }
        }
        Task { do { try await listener.start() } catch { log("spoken listener are off: \(error)") } }
    }

    /// What can change while the app runs.
    private func useSettings() {
        flow.wait = settings.listenSeconds
        let problems = keys.use(settings.shortcuts)
        popup.keys = [.dismiss: keys.shortcuts[.dismiss]?.label, .stop: keys.shortcuts[.stop]?.label].compactMapValues { $0 }
        menuBar.shortcut = keys.shortcuts[.talk]?.label
        log("shortcuts: " + HotKeys.Key.allCases.map { "\($0.name) \(keys.shortcuts[$0]?.label ?? "off")" }.joined(separator: ", "))
        if !problems.isEmpty { tell(problems.joined(separator: ". ")) } else if note?.hasPrefix("The shortcut") == true { note = nil }
    }

    func applicationWillTerminate(_: Notification) {
        session.stop()
    }

    private func repeating(_ seconds: Double, _ action: @escaping (Controller) -> Void) {
        let timer = Timer(timeInterval: seconds, repeats: true) { [weak self] _ in MainActor.assumeIsolated { if let self { action(self) } } }
        RunLoop.main.add(timer, forMode: .common)
    }

    // What you do

    private func called() {
        guard !microphone.isPaused else { return tell("Another app is using the microphone") }
        note = nil
        if !permissions.waiting.isEmpty { return askPermission() }  // first the question that is waiting
        guard session.state.isReady || session.state.talk != .off else { return tell("Claude is still starting") }
        listener.stop()
        act(flow.update(talk, isBusy: session.state.isWorking, isVoice: false, at: now) + flow.called(at: now))
    }

    /// The call as you would notice it: on a speaker that plays late, it is still talking a moment longer.
    private var talk: Flow.Talk {
        let talk = session.state.talk
        return talk == .listening && !canListen && -callSpokeAt.timeIntervalSinceNow < 1 ? .speaking : talk
    }

    /// Whether the call can listen while it talks, on the speaker it uses now.
    private var canListen = true
    private var callSpokeAt = Date.distantPast
    private var echoes = (speaker: UInt32(0), count: 0)
    private func checkSpeaker() {
        let speaker = Speaker.ofCall
        if speaker != echoes.speaker { echoes = (speaker, 0) }
        canListen = Speaker.canListen(speaker) && echoes.count < 2  // some others play late too, and show it
    }

    /// Its own voice can sound like the name for a moment, before the app knows what is being played.
    private func nameHeard() {
        log("name heard")
        if session.state.talk == .speaking, !flow.isSilent, -quietAt.timeIntervalSinceNow < 2 { return }
        if listener.isAsking { return }  // it waits for a yes or no now
        called()
    }

    private func press(_ button: Popup.Button) {
        log("pressed \(button.rawValue)")
        switch button {
        case .dismiss: dismiss()
        case .stop: stopEverything()
        case .yes, .no: listener.stop(); permissions.answer(button == .yes)
        case .show: note = nil; window.show()
        }
    }

    /// Leave me alone: ends the talking, the listening or the message. Work goes on, and its result is still said.
    private func dismiss(spoken: Bool = false) {
        note = nil
        if popup.state == .working { hidesWork = true }
        if session.state.talk == .connecting { session.hangUp() }
        act(flow.dismiss(at: now, for: spoken || flow.isOpen ? 4 : 0))  // it may still answer what you just said
        popup.dismiss()
    }

    /// Ends the work, the talking and the questions.
    private func stopEverything() {
        listener.stop()
        note = nil
        if !permissions.waiting.isEmpty { permissions.answer(false) }
        if session.state.isWorking { stoppingSince = now }
        session.stopWork()
        act(flow.dismiss(at: now, for: 8))
    }
    private var stoppingSince: Double?

    /// Until it has really stopped. A key press can get lost, so it tries again.
    private func checkStopping(_ state: Session.State) {
        guard let since = stoppingSince else { return }
        if !state.isWorking { stoppingSince = nil; stoppedUntil = now + 1; log("stopped") }
        else if now - since > 10 { stoppingSince = nil; tell("It did not stop. Show its screen to end it there") }
        else if now - stoppedAt > 2.5 { stoppedAt = now; if now - since > 2 { session.stopWork() } }
    }
    private var stoppedAt = 0.0
    private var stoppedUntil = 0.0
    private var hidesWork = false

    // What happens

    private func tick() {
        let state = session.state
        if state.talk == .speaking || listener.isSpeaking { spokeAt = .now } else { quietAt = .now }
        if state.talk == .speaking {
            if -callSpokeAt.timeIntervalSinceNow > 0.5, -saidAt.timeIntervalSinceNow > 1.5 { said = "" }  // the words come a bit later
            callSpokeAt = .now
            popup.isFollowing = true
        }
        listener.check()
        let isVoice = microphone.isVoice && -spokeAt.timeIntervalSinceNow > 0.8  // else it is Claude's own
        act(flow.update(talk, isBusy: state.isWorking, isVoice: isVoice, at: now))
        silencer.isOn = flow.isSilent && state.talk != .off
        checkStopping(state)
        keepEars()
        if wasBusy, !state.isWorking { workEnded() }
        wasBusy = state.isWorking
        checkClick(state)
        draw(state)
    }

    private func act(_ actions: [Flow.Action]) {
        for action in actions {
            log("\(action)")
            switch action {
            case .startCall: session.startCall()
            case .hangUp: session.hangUp()
            case .chime: Chime.play(); popup.isFollowing = false
            case .failed: session.hangUp(); tell("The call did not start. Say \u{201C}Claude\u{201D} to try again")
            case .openEars, .closeEars: break  // keepEars does it, and repeats it if a key press got lost
            }
        }
    }

    /// Mutes the call unless it may listen.
    private var turnedAt = Date.distantPast
    private func keepEars() {
        let state = session.state
        guard state.talk != .off, state.talk != .connecting else { return popup.hears = listener.isListening }
        let wouldHearItself = talk == .speaking && !canListen && !flow.isSilent
        let open = flow.isOpen && !wouldHearItself && !listener.isAsking
        popup.hears = !state.isMuted && open || listener.isListening
        guard state.isMuted == open, -turnedAt.timeIntervalSinceNow > 0.4 else { return }
        turnedAt = .now
        session.setMuted(!open)
    }

    private func heard(_ byClaude: Bool, _ text: String) {
        log("\(byClaude ? "Claude" : "You"): \(text)")
        guard byClaude else {
            popup.yours = text
            switch Command(text) {
            case .dismiss: return dismiss(spoken: true)
            case .stop: return stopEverything()
            case nil: break
            }
            guard flow.isEcho(text) else { return }
            log("it heard itself")
            echoes.count += 1
            return act(flow.dismiss(at: now, for: 4))  // better quiet than in a loop
        }
        (said, saidAt) = (text, .now)
        flow.said(text)
    }

    private func workEnded() {
        hidesWork = false
        permissions.workEnded()
        if session.state.talk == .off, !report.isEmpty {  // it took so long that the call ended
            note = report
            if !microphone.isPaused { listener.say(report) }
        }
        report = ""
    }

    private func askPermission() {
        guard !permissions.waiting.isEmpty else { return listener.stop() }
        act(flow.close())  // the call must not hear the question or your answer
        log("asks: \(permissions.question)")
        listener.ask(permissions.question) { [weak self] yes in
            self?.log("answer: \(yes ? "yes" : "no")")
            self?.permissions.answer(yes)
        }
    }

    /// Some questions of Claude only take a key on its own screen. Bring it to the front, and say so.
    private func checkClick(_ state: Session.State) {
        guard state.needsClick, permissions.waiting.isEmpty else { return (clickSince, clickShown) = (nil, false) }
        clickSince = clickSince ?? .now
        guard !clickShown, -clickSince!.timeIntervalSinceNow > 1.5 else { return }
        clickShown = true
        log("needs a click")
        window.show()
        listener.say("There is a question on the screen that only you can answer.")
    }

    /// Step aside when a meeting or a recording starts: an open call would make it quiet there.
    private func checkOtherApps() {
        let recording = OtherApps.recording()
        if !recording.isEmpty { recordedAt = .now }
        let isPaused = -recordedAt.timeIntervalSinceNow < 2  // apps often stop and start again
        guard isPaused != microphone.isPaused else { return }
        log(isPaused ? "microphone is used by \(recording)" : "listening again")
        microphone.isPaused = isPaused
        menuBar.isPaused = isPaused
        if isPaused { act(flow.close()); session.hangUp() }
    }

    private func tell(_ text: String) {
        log(text)
        note = text
    }

    private func draw(_ state: Session.State) {
        popup.hasWork = state.isWorking
        let isVoice = microphone.isTalking && -spokeAt.timeIntervalSinceNow > 0.8
        if isVoice != popup.isVoice, flow.isOpen { log(isVoice ? "you talk" : "pause") }
        popup.isVoice = isVoice
        popup.timeLeft = popup.isVoice ? 1 : flow.timeLeft(at: now)
        if !permissions.waiting.isEmpty, listener.isAsking { popup.show(.asking, popupQuestion) }
        else if stoppingSince != nil { popup.show(.stopping) }
        else if now < stoppedUntil { popup.show(.stopped) }
        else if let note { popup.show(.note, note) }
        else if state.talk == .speaking, !flow.isSilent { popup.show(.speaking, said) }
        else if flow.isOpen, talk == .connecting || talk == .off { drawLoading() }
        else if flow.isOpen { popup.show(state.talk == .thinking ? .thinking : .listening) }
        else if state.isWorking, !hidesWork { popup.show(.working) }
        else { popup.show(.hidden) }
        keys.set(.dismiss, on: flow.isOpen || state.talk == .speaking && !flow.isSilent)
        let isActive = flow.isOpen || state.isWorking || state.talk == .speaking || !permissions.waiting.isEmpty
        keys.set(.stop, on: isActive && !(keys.shortcuts[.stop]?.belongsToTerminals == true && isTerminalInFront))
    }

    /// From the name to the sound. It has heard you, but cannot listen yet.
    private func drawLoading() {
        if popup.state != .connecting { (loadingSince, spokeEarly) = (now, false) }
        let seconds = now - loadingSince
        if seconds > 1.6, microphone.isTalking { spokeEarly = true }
        popup.show(.connecting, spokeEarly ? "Wait for the sound" : seconds > 5 ? "Still connecting" : "")
    }
    private var loadingSince = 0.0
    private var spokeEarly = false

    /// There, Control-C and the like already mean something, so they stay theirs.
    private var isTerminalInFront: Bool {
        let app = NSWorkspace.shared.frontmostApplication?.bundleIdentifier?.lowercased() ?? ""
        return ["com.apple.terminal", "iterm", "warp", "ghostty", "kitty", "alacritty", "wezterm", "vscode", "cursor", "windsurf"].contains { app.contains($0) }
    }

    private var popupQuestion: String { "\(permissions.question)\n\(permissions.details)" }

    private func log(_ text: String) { print(Date.now.formatted(date: .omitted, time: .standard), text) }
}
