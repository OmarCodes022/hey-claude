import AppKit

/// Joins the parts. Flow decides when to listen, Claude does everything else.
@MainActor
final class Controller: NSObject, NSApplicationDelegate {
    private let settings = Settings()
    private lazy var session = Session(settings: settings)
    private lazy var microphone = Microphone(net: settings.wakeSound, over: settings.wakeSoundOver)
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
    private let captions = Captions()
    private let callSound = Playback(of: OtherApps.call)
    private var isCaptioned = false  // what it says now came without its text
    private var said = ""  // the last thing Claude said
    private var saidAt = Date.distantPast
    private var report = ""  // the last thing the session wrote
    private var note: String?
    private var spokeAt = Date.distantPast
    private var quietAt = Date.distantPast  // the last moment nobody spoke
    private var clickSince: Date?
    private var clickShown = false
    private var clickTold = false
    private var recordedAt = Date.distantPast
    private var wasBusy = false
    private var now: Double { ProcessInfo.processInfo.systemUptime }

    func applicationDidFinishLaunching(_: Notification) {
        do { try permissions.start() } catch { log("already running"); return NSApp.terminate(nil) }
        permissions.onChange = { [weak self] in self?.askPermission() }
        popup.press = { [weak self] in self?.press($0) }
        popup.talk = { [weak self] in self?.log("clicked"); self?.called() }
        session.onSaid = { [weak self] byClaude, text in MainActor.assumeIsolated { self?.heard(byClaude, text) } }
        session.onReport = { [weak self] text in MainActor.assumeIsolated { self?.wrote(text) } }
        session.onJob = { [weak self] in MainActor.assumeIsolated { self?.gotJob() } }
        session.onProblem = { [weak self] text in MainActor.assumeIsolated { self?.tell(text, hasMore: true) } }
        microphone.onCall = { [weak self] in MainActor.assumeIsolated { self?.nameHeard() } }
        microphone.onAlmost = { [weak self] looks, own in MainActor.assumeIsolated { self?.log("maybe its name: \(looks) looks, in its own words \(own)") } }
        microphone.onLevel = { [weak self] level in MainActor.assumeIsolated { self?.popup.trail.hear(Double(level)) } }
        microphone.onSound = { [weak self] sound, likeness in DispatchQueue.main.async { MainActor.assumeIsolated { self?.listener.hear(sound, likeness) } } }
        listener.onPlayed = { [weak self] in self?.log("not from you: \($0)") }
        session.start()
        menuBar.isPaused = false
        menuBar.switches = [Login.toggle { [weak self] in self?.tell($0) }] + Access.switches(settings) { [weak self] in self?.session.restart(); if self?.settings.hasFullAccess == true { self?.window.show() } }
        useSettings()
        keys.set(.talk, on: true)
        repeating(0.05) { $0.tick() }
        repeating(1) { controller in
            if controller.settings.reload() { controller.useSettings() }
            OtherApps.look()
            controller.microphone.playback.follow()
            controller.callSound.follow()
            controller.microphone.check()
            controller.checkOtherApps()
            controller.checkMicrophone()
            controller.checkSpeaker()
        }
        Task {
            if await !microphone.start() { tell("Turn on the microphone for Claude Voice in System Settings") }
            if !microphone.hasNet { tell("There is no trained name yet. Use the shortcut") }
        }
        microphone.voice = callSound
        callSound.onSound = { [weak self] sound in DispatchQueue.main.async { MainActor.assumeIsolated { self?.captions.hear(sound) } } }
        Task { do { try await captions.start() } catch { log("captions are off: \(error)") } }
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
        if let deafness { return tell(deafness) }
        note = nil
        if askedAt != nil {  // first the question that is waiting
            Chime.play()
            return hasSpoken = true
        }
        guard session.state.isReady || session.state.talk != .off else { return tell("Claude is still starting") }
        listener.stop()
        calledAt = now
        act(flow.update(talk, isBusy: session.state.isWorking, isVoice: false, hasJob: job.isOpen, at: now) + flow.called(at: now))
    }

    /// The call as you would notice it: on a speaker that plays late, it is still talking a moment longer.
    private var talk: Flow.Talk {
        let talk = session.state.talk
        return talk == .listening && isSpeakerLate && -callSpokeAt.timeIntervalSinceNow < 1 ? .speaking : talk
    }

    /// Whether its speaker plays later than the call thinks. Then it would still hear its own last words.
    private var isSpeakerLate = false
    private var callSpokeAt = Date.distantPast
    private var startedTalking = 0.0
    private var echoes = (speaker: UInt32(0), count: 0)
    private func checkSpeaker() {
        let speaker = Speaker.ofCall
        if speaker != echoes.speaker { echoes = (speaker, 0) }
        isSpeakerLate = Speaker.playsLate(speaker) || echoes.count > 1  // some others do too, and show it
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
        if popup.state == .working || job.isOpen { hidesWork = true }
        if session.state.talk == .connecting { session.hangUp() }
        // It may still say something about what came before. But not to hear a result would be as if the work had stopped.
        act(flow.dismiss(at: now, for: untold.isEmpty && (spoken || flow.isOpen || session.state.isWorking) ? 4 : 0))
        dismissedAt = now
        popup.dismiss()
    }

    /// Ends the work, the talking and the questions.
    private func stopEverything() {
        listener.stop()
        (note, report, untold) = (nil, "", "")
        job.drop()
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
        else if now - since > 10 { stoppingSince = nil; tell("It did not stop. Show its screen to end it there", hasMore: true) }
        else if now - stoppedAt > 2.5 { stoppedAt = now; if now - since > 2 { session.stopWork() } }
    }
    private var stoppedAt = 0.0
    private var stoppedUntil = 0.0
    private var hidesWork = false

    // What happens

    private func tick() {
        let state = session.state, tickedAt = now
        if state.talk == .speaking || listener.isSpeaking { spokeAt = .now } else { quietAt = .now }
        if state.talk == .speaking {
            if -callSpokeAt.timeIntervalSinceNow > 0.3 { startedTalking = tickedAt; log("Claude talks") }
            if -callSpokeAt.timeIntervalSinceNow > 1.2 { isCaptioned = false; captions.begin() }  // a shorter pause belongs to it
            if -callSpokeAt.timeIntervalSinceNow > 0.5, -saidAt.timeIntervalSinceNow > 1.5 { said = "" }  // the words come a bit later
            callSpokeAt = .now
            if !flow.isSilent { (popup.isFollowing, popup.hasSpoken) = (true, false) }  // else you called it, and want to talk
            if said.isEmpty, now - startedTalking > 1.8, !captions.text.isEmpty, !isCaptioned {
                isCaptioned = true  // usually its text is there by then
                log("captions")
            }
        } else if -callSpokeAt.timeIntervalSinceNow > 1 { captions.end() }
        listener.check()
        microphone.isComparing = listener.isListening
        let isVoice = microphone.isVoice && -spokeAt.timeIntervalSinceNow > 0.8  // else it is Claude's own
        if state.talk == .speaking { talkedAt = now }
        job.update(isWorking: state.isWorking, talkStart: startedTalking, talkEnd: talkedAt, at: now)
        if job.isOpen, flow.isOpen, calledAt < jobAt, !isVoice, state.talk != .speaking { act(flow.close()) }  // from now on only its name
        act(flow.update(talk, isBusy: state.isWorking, isVoice: isVoice, hasJob: job.isOpen, at: now))
        silencer.isOn = (flow.isSilent || listener.isSpeaking) && state.talk != .off  // never two voices
        microphone.isTalkedOver = state.talk == .speaking && !silencer.isOn
        if startedTalking == tickedAt { wasSilent = flow.isSilent }
        checkPermission(state)
        checkStopping(state)
        keepEars()
        if wasBusy, !state.isWorking { workEnded() }
        if wasOff, state.talk != .off { isLate = state.isWorking } else if !wasBusy, state.isWorking { isLate = false }
        (wasBusy, wasOff) = (state.isWorking, state.talk == .off)
        checkUntold(state)
        checkClick(state)
        draw(state)
    }

    private func act(_ actions: [Flow.Action]) {
        for action in actions {
            log("\(action)")
            switch action {
            case .startCall: session.startCall()
            case .hangUp: session.hangUp()
            case .chime: Chime.play(); (popup.isFollowing, popup.hasSpoken) = (false, false)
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
        let open = flow.isOpen && askedAt == nil && !listener.isSpeaking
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

    private var reportedAt = 0.0
    private func wrote(_ text: String) { (report, reportedAt) = (text, now) }

    private func workEnded() {
        hidesWork = false
        permissions.workEnded()
        if !report.isEmpty { untold = report; job.done(at: reportedAt); flow.expectResult() }
        report = ""
    }

    /// The call tells you the result. But a call that started after the work did stays quiet about it, and there may be none.
    private var untold = ""
    private var dismissedAt = 0.0
    private var wasSilent = false  // when it began to talk the last time
    private func checkUntold(_ state: Session.State) {
        guard !untold.isEmpty, !microphone.isPaused, state.talk != .speaking else { return }
        if Job.isTold(reportedAt, startedTalking, talkedAt) {
            if wasSilent, startedTalking > dismissedAt {  // told while it was still silent for something else, so at least show it
                (note, popup.hasMore) = (untold, true)
                Chime.play()
                log("its result was not heard")
            }
            return untold = ""
        }
        let isQuiet = state.talk == .listening && !microphone.isTalking && now - reportedAt > (isLate ? 6 : 15) && -callSpokeAt.timeIntervalSinceNow > 6
        guard state.talk == .off || isQuiet else { return }
        (note, popup.hasMore) = (untold, true)
        if canTell { log("Claude did not tell it"); Chime.play() } else { macSays(untold) }
        job.drop()
        untold = ""
    }

    /// Whether Claude's own voice can tell you things. Then the Mac's voice stays out of it, even if he is late.
    private var canTell: Bool { session.state.talk != .off && !isLate }
    private var isLate = false  // the call started after the work did, and knows nothing of it
    private var wasOff = true

    /// Only for when Claude's own voice cannot.
    private func macSays(_ text: String) {
        log("the Mac says: \(text)")
        listener.say(text)
    }

    // Permissions. The voice of the call notices them by itself and asks, but it cannot take the answer. So our own ears do,
    // once it has finished. The Mac's voice is only there for when there is no call that could.

    private static let patience = 3.0  // seconds for the call to begin. Measured: it takes about one
    private var askedAt: Double?
    private var hasSpoken = false  // about the question that waits now

    private func askPermission() {
        listener.stop()
        guard !permissions.waiting.isEmpty else { return askedAt = nil }
        log("asks: \(permissions.question)")
        act(flow.close())
        (askedAt, hasSpoken) = (now, session.state.talk != .speaking && now - startedTalking < 1.5)
    }

    private func checkPermission(_ state: Session.State) {
        guard let since = askedAt, !microphone.isPaused else { return }
        if state.talk == .speaking {
            if startedTalking > since - 1.5 || now - since > 2 { hasSpoken = true }  // it often knows before we do. Else it still says something older
            if listener.isListening { listener.stop() }  // or it takes the words of the call for yours
        } else if hasSpoken {
            if !listener.isAsking, -callSpokeAt.timeIntervalSinceNow > (isSpeakerLate ? 1.2 : 0.5) { listener.wait(for: answered) }
        } else if !listener.isAsking, now - since > Self.patience || state.talk == .off {
            if canTell {
                log("Claude does not ask, so only the pop-up does")
                Chime.play()
                return hasSpoken = true
            }
            log("the Mac asks")
            listener.ask(permissions.question, then: answered)
        }
    }

    private func answered(_ yes: Bool) {
        log("answer: \(yes ? "yes" : "no")")
        permissions.answer(yes)
    }

    /// Some questions of Claude only take a key on its own screen. Bring it to the front, and say so.
    private func checkClick(_ state: Session.State) {
        guard state.needsClick, permissions.waiting.isEmpty else { return (clickSince, clickShown, clickTold) = (nil, false, false) }
        clickSince = clickSince ?? .now
        if state.talk == .speaking { clickTold = true }
        if !clickTold, !canTell, !microphone.isPaused, state.talk == .off || -clickSince!.timeIntervalSinceNow > Self.patience {
            clickTold = true
            macSays("There is a question on the screen that only you can answer.")
        }
        guard !clickShown, -clickSince!.timeIntervalSinceNow > 1.5 else { return }
        clickShown = true
        log("needs a click")
        window.show()
        Chime.play()
    }

    /// Step aside when a meeting or a recording starts: an open call would make it quiet there.
    private func checkOtherApps() {
        let recording = OtherApps.recording()
        if !recording.isEmpty { recordedAt = .now }
        let isPaused = -recordedAt.timeIntervalSinceNow < 2  // apps often stop and start again
        guard isPaused != microphone.isPaused else { return }
        log(isPaused ? "microphone is used by \(recording)" : "listening again")
        microphone.isPaused = isPaused
        menuBar.isPaused = isPaused || deafness != nil
        if isPaused { act(flow.close()); session.hangUp() }
    }

    /// For example with the lid closed, which turns off the Mac's own microphone.
    private var deafness: String?
    private func checkMicrophone() {
        let new = microphone.dead.map { "No sound comes from \($0). Is the lid closed, or is it muted?" }
        guard (new == nil) != (deafness == nil) else { return }
        if let new { tell(new) } else { log("it hears again"); if note == deafness { note = nil } }
        deafness = new
        menuBar.isPaused = new != nil || microphone.isPaused
    }

    /// hasMore: Claude's screen shows more about it.
    private func tell(_ text: String, hasMore: Bool = false) {
        log(text)
        (note, popup.hasMore) = (text, hasMore)
    }

    private func draw(_ state: Session.State) {
        let hasWork = job.isOpen || state.hasAgents
        popup.hasWork = hasWork
        let isVoice = microphone.isTalking && -spokeAt.timeIntervalSinceNow > 0.8
        if isVoice != popup.isVoice, flow.isOpen { log(isVoice ? "you talk" : "pause") }
        popup.isVoice = isVoice
        popup.timeLeft = popup.isVoice ? 1 : flow.timeLeft(at: now)
        if askedAt != nil { popup.show(.asking, popupQuestion) }
        else if stoppingSince != nil { popup.show(.stopping) }
        else if now < stoppedUntil { popup.show(.stopped) }
        else if let note { popup.show(.note, note) }
        else if state.talk == .speaking, !flow.isSilent { drawTalking() }
        else if flow.isOpen, talk == .connecting || talk == .off { drawLoading() }
        else if flow.isOpen, state.talk == .thinking, now - (thinksSince ?? now) > 1 { popup.show(.thinking) }
        else if flow.isOpen {
            if isVoice, microphone.isSaying { (popup.isFollowing, popup.hasSpoken) = (false, true) }  // now you do, so it is like after its name
            popup.show(popup.isFollowing ? .following : .listening, popup.isFollowing ? spoken : "")
        }
        else if hasWork, !hidesWork { popup.show(.working) }
        else { popup.show(.hidden) }
        thinksSince = state.talk == .thinking ? thinksSince ?? now : nil
        keys.set(.dismiss, on: flow.isOpen || state.talk == .speaking && !flow.isSilent)
        let isActive = flow.isOpen || state.isWorking || state.talk == .speaking || !permissions.waiting.isEmpty
        keys.set(.stop, on: isActive && !(keys.shortcuts[.stop]?.belongsToTerminals == true && isTerminalInFront))
    }

    /// Its first words do not get a screen when they only start a job: Working stays, or comes in their place.
    private func drawTalking() {
        if job.isOnlyStart(startedTalking, at: now) { if !hidesWork { popup.show(.working) }; return }
        if spoken.isEmpty, now - startedTalking < 1, popup.state == .listening || popup.state == .working { return }  // it is not clear yet
        popup.show(.speaking, spoken)
    }

    private var job = Job()
    private var jobAt = 0.0, calledAt = 0.0, talkedAt = 0.0
    private var thinksSince: Double?
    private func gotJob() {
        log("got a job")
        (jobAt, hidesWork) = (now, false)
        job.start(at: now)
    }

    /// From the name to the sound. It has heard you, but cannot listen yet.
    private func drawLoading() {
        if popup.state != .connecting { (loadingSince, spokeEarly) = (now, false) }
        let seconds = now - loadingSince
        if seconds > 1.6, microphone.isTalking { spokeEarly = true }
        popup.show(.connecting, spokeEarly ? "Wait for the sound" : seconds > 5 ? "Still getting ready" : "")
    }
    private var loadingSince = 0.0
    private var spokeEarly = false

    /// There, Control-C and the like already mean something, so they stay theirs.
    private var isTerminalInFront: Bool {
        let app = NSWorkspace.shared.frontmostApplication?.bundleIdentifier?.lowercased() ?? ""
        return ["com.apple.terminal", "iterm", "warp", "ghostty", "kitty", "alacritty", "wezterm", "vscode", "cursor", "windsurf"].contains { app.contains($0) }
    }

    /// Hovering shows all of it. Its own text is better than ours, once it is there.
    private var spoken: String {
        guard isCaptioned else { return said }
        return !popup.isExpanded ? captions.text : said.isEmpty ? captions.all : said
    }

    private var popupQuestion: String { "\(permissions.question)\n\(permissions.details)" }

    private func log(_ text: String) { print(Date.now.formatted(date: .omitted, time: .standard), text) }
}
