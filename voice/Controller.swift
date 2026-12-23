import AppKit

/// Joins the parts. Flow decides when to listen, Claude does everything else.
@MainActor
final class Controller: NSObject, NSApplicationDelegate {
    let settings = Settings()
    lazy var session = Session(settings: settings)
    lazy var microphone = Microphone(net: settings.wakeSound, over: settings.wakeSoundOver)
    lazy var window = ClaudeWindow(session: session)
    lazy var menuBar = MenuBar(listen: { [weak self] in self?.called() }, showClaude: { [weak self] in self?.window.show() })
    lazy var keys = HotKeys { [weak self] key in
        MainActor.assumeIsolated { key == .talk ? self?.called() : self?.press(key == .stop ? .stop : .dismiss) }
    }
    let listener = Listener()
    let permissions = Permissions()
    let popup = Popup()

    var flow = Flow()
    let silencer = Silencer()
    let captions = Captions()
    let callSound = Playback(of: OtherApps.call)
    var isCaptioned = false  // what it says now came without its text
    var said = ""  // the last thing Claude said
    var saidAt = Date.distantPast
    var report = ""  // the last thing the session wrote
    var note: String?
    var spokeAt = Date.distantPast
    var quietAt = Date.distantPast  // the last moment nobody spoke
    var clickSince: Date?
    var clickShown = false
    var clickTold = false
    var recordedAt = Date.distantPast
    var wasBusy = false
    var now: Double { ProcessInfo.processInfo.systemUptime }

    // Talking
    /// Whether its speaker plays later than the call thinks. Then it would still hear its own last words.
    var isSpeakerLate = false
    var callSpokeAt = Date.distantPast
    var startedTalking = 0.0

    // Stopping
    var stoppingSince: Double?
    var stoppedAt = 0.0
    var stoppedUntil = 0.0
    var hidesWork = false

    // Results
    var reportedAt = 0.0
    var untold = ""
    var dismissedAt = 0.0
    var wasSilent = false  // when it began to talk the last time
    var isLate = false  // the call started after the work did, and knows nothing of it
    var wasOff = true

    // Questions
    static let patience = 3.0  // seconds for the call to begin. Measured: it takes about one
    var askedAt: Double?
    var hasSpoken = false  // about the question that waits now

    // Surroundings
    var echoes = (speaker: UInt32(0), count: 0)
    var deafness: String?

    // The screen
    var job = Job()
    var jobAt = 0.0, calledAt = 0.0, talkedAt = 0.0
    var thinksSince: Double?
    var loadingSince = 0.0
    var spokeEarly = false

    // Hearing
    var turnedAt = Date.distantPast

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
    func useSettings() {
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

    func repeating(_ seconds: Double, _ action: @escaping (Controller) -> Void) {
        let timer = Timer(timeInterval: seconds, repeats: true) { [weak self] _ in MainActor.assumeIsolated { if let self { action(self) } } }
        RunLoop.main.add(timer, forMode: .common)
    }

    // What happens

    func tick() {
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

    func act(_ actions: [Flow.Action]) {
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
    func keepEars() {
        let state = session.state
        guard state.talk != .off, state.talk != .connecting else { return popup.hears = listener.isListening }
        let open = flow.isOpen && askedAt == nil && !listener.isSpeaking
        popup.hears = !state.isMuted && open || listener.isListening
        guard state.isMuted == open, -turnedAt.timeIntervalSinceNow > 0.4 else { return }
        turnedAt = .now
        session.setMuted(!open)
    }

    func heard(_ byClaude: Bool, _ text: String) {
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
}
