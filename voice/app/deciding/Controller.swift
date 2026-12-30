import AppKit

/// Joins the parts. Flow decides when to listen, Claude does everything else.
@MainActor
final class Controller: NSObject, NSApplicationDelegate {
    let settings = Settings()
    lazy var session = Session(settings: settings)
    lazy var microphone = Microphone(net: settings.wakeSound, checker: settings.wakeChecker, isLong: settings.isLongName)
    lazy var window = ClaudeWindow(session: session)
    lazy var menuBar = MenuBar(listen: { [weak self] in self?.called() }, showClaude: { [weak self] in self?.window.show() })
    lazy var keys = HotKeys(released: { [weak self] in MainActor.assumeIsolated { self?.talkReleased() } }, spoiled: { [weak self] in MainActor.assumeIsolated { self?.talkSpoiled() } }) { [weak self] key in
        MainActor.assumeIsolated { key == .talk ? self?.talkPressed() : self?.press([.stop: .stop, .yes: .yes, .no: .no][key] ?? .dismiss) }
    }
    let listener = Listener()
    let permissions = Permissions()
    let popup = Popup()

    var flow = Flow()
    let silencer = Silencer(of: { OtherApps.look(); let playing = OtherApps.voices(); return playing.isEmpty ? OtherApps.call() : playing }, on: { Speaker.id(Speaker.ofCall) })
    let quieter = Silencer(of: OtherApps.media, on: { Speaker.id(Speaker.usual) })  // music and videos, while you two talk
    var talkedTogetherAt = -Double.infinity
    let captions = Captions()
    let overheard = Overheard()
    let callSound = Playback(of: OtherApps.call, removes: true)
    var isCaptioned = false  // what it says now came without its text
    var said = ""  // the last thing Claude said
    var saidAt = Date.distantPast
    var report = ""  // the last thing the session wrote
    var told: [String: Phrase] = [:]  // see tell
    var note: String?, covered: (note: String, more: Popup.Button?, ends: (text: String, isOver: () -> Bool)?)?  // and what the message about a used microphone lies on
    var spokeAt = Date.distantPast
    var quietAt = Date.distantPast  // the last moment nobody spoke
    var clickSince: Date?
    var clickShown = false, clickGoneAt: Double?
    var clickTold = false
    var recordedAt = Date.distantPast
    var wasBusy = false
    var screenQuestion: (question: ScreenQuestion, id: Int, answeredAt: Double?)?
    var waitsUntil: Double?, unclearUntil = -Double.infinity  // for a spoken yes or no
    var dictationRound = 0  // grows with each language
    var restartsForYou = false  // you changed something, so you know why
    var idleSince: Double?, openedAt = -Double.infinity, reopens = false  // of the call that is open in advance
    let alarms = Alarms()
    var sleepsUntil = 0.0, awake: NSObjectProtocol?, timerWish: TimerWish?, lastJob = ""  // for timers
    var saidLimitAt = -Double.infinity
    var asksAgain = false, offeredAt: Double?, turnEndedAt = -Double.infinity, clickAnsweredAt = -Double.infinity  // a question of the app that Claude asks you
    var freeUntil = -Double.infinity  // until then you can answer a question with anything, not only yes or no
    var hasCalledBack = false  // this call began in the middle of the work, so it does not know the result by itself
    var waitsForYou = false, waitedAt = -Double.infinity  // a permission, or a question on Claude's screen
    var now: Double { ProcessInfo.processInfo.systemUptime }

    // Talking
    /// Whether its speaker plays later than the call thinks. Then it would still hear its own last words.
    var isSpeakerLate = false
    var callSpokeAt = Date.distantPast
    var startedTalking = 0.0

    // Holding the key
    var talkKey = TalkKey()
    var hold = (wasHeard: false, hasVoice: false)  // since you hold it
    /// What it said while you held the key, so that nobody heard it: when it began, its words, and when you talked last and let go.
    var unheard = (since: -1.0, words: "", voiceAt: 0.0, letGoAt: 0.0)
    var awaitsSince: Double?  // you let go, and have heard no answer yet
    var sent: (at: Double, hasVoice: Bool)?  // you let go, and it has not reacted yet
    var quick: NSObjectProtocol?

    // Stopping
    var stoppingSince: Double?
    var stoppedAt = 0.0
    var stoppedUntil = 0.0
    var hidesWork = false
    var isHeldBack = false, heardYouAt = -Double.infinity  // you say something, so nothing is sent
    var stopsUntil = 0.0

    // Results
    var reportedAt = 0.0
    var untold = ""
    var dismissedAt = 0.0
    var wasSilent = false, cameFirst = false  // when it began to talk the last time; and only because you had just called
    var isLate = false  // the call started after the work did, and knows nothing of it
    var wasOff = true
    var relayed: Relay?, callsForRelayAt: Double?, laterRelays: [Relay] = []  // what Claude has to tell you for the app
    var noteAtWork = false  // the session only answers such a note, so what it writes is no result
    var relaySpeech = -1.0, toldRelay: Relay?, oddSince: Double?, needsOwnVoice = false
    var offer: (version: String, text: String, at: Double, seen: Double)?  // of an update, while it is on the screen
    var doneWords: (String, at: Double)?, heardHimAt = -Double.infinity, saidMoreAt = -Double.infinity, lookedAt = 0.0  // of simple wishes
    var isLocked = false, lockedOutAt: Double?
    /// The Mac is locked, and you do not want it to work then. Claude Code may have been told otherwise, so the app sees to it itself.
    var isShutOut: Bool { isLocked && !settings.whileLocked }
    var callsAgainUntil = 0.0  // you called just when it was gone
    var finished: [String] = [], hasTurned = false  // results of the requests before this one
    var newSounds = NewSounds()
    /// Another one in tests.
    lazy var hasNewSound: () -> Bool = { [weak self] in
        OtherApps.look()
        let playing = OtherApps.media()
        return self?.newSounds.has(among: playing, at: ProcessInfo.processInfo.systemUptime) == true
    }
    var lacks: Permit?, lacksSound = false  // see checkAccess
    var update = Update.no { didSet { if update != oldValue { appWindow.model.objectWillChange.send() } } }
    var signIns = 0  // each press of the button, and each end of one
    var noteEnds: (text: String, isOver: () -> Bool)?  // when a note is not true any more

    // Questions
    static let patience = 3.0  // seconds for the call to begin. Measured: it takes about one
    var askedAt: Double?
    var hasSpoken = false  // about the question that waits now
    var restartsSoon = false, startsFresh = false, pausesSoon: Pause?  // what Claude changed itself
    var laterSince: Double?, laterEndedAt = 0.0, laterText: String?  // work that ended by itself, and what came of it
    var endedInNote = false  // work behind ended while he was at a note of the app
    var laterTexts: [String] = [], laterWaits = false, laterSaid = ""  // of those before it; he was just telling something else, or it was your turn; what you heard him say meanwhile
    var behind = Behind() { didSet { if behind.jobs != oldValue.jobs { behind.keep() } } }
    let sign = Signs()
    var endedJobAt = -Double.infinity, askedWhatAt = -Double.infinity  // one behind has ended; the app has asked what came of it
    var held: Double?, heldLine: (text: String, at: Double)?, heardLines: [(text: String, at: Double)] = []  // see Controller+Held; what you have heard him say
    var stopSaidAt = -Double.infinity  // for a job behind
    var trim = Trim()  // of what he says to a result
    var workBeganAt = -Double.infinity
    var aside: (title: String, since: Date, request: Int)?, looks = (request: -1, count: 0)  // what he does in front has gone to the edge; how often he was asked about it, see Controller+Outlook
    var titles: [Int: String] = [:], before = "", stepName = ""  // what Claude calls each request; the one before this; what he calls his first step
    var landsAt = 0.0  // a small bubble is on its way to the middle
    var requests = 0, joined = false, waiting: String?  // how many there were; he is at more than one in the same turn; the one that he has not got yet
    var rangAt = -Double.infinity, tookBack = false  // what he writes next can be that it was too late
    var stoppedAllAt = -Double.infinity, tookBackAt = -Double.infinity, endedAt: [String: Double] = [:], stoppedIds: Set<String> = [], askedTwice: Set<String> = []  // you ended all; jobs behind that he was asked to end; what he has ended
    var request = ""  // what runs beside, and your newest words that he works on
    var systemAsks = false, systemNote: String?, remindsAt: Double?  // a window of macOS itself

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
    var turnedAt = 0.0

    // The app around it
    lazy var appWindow = AppWindow(model: Model(app: self))
    var hasBegun = false
    var pausedUntil: Date?
    var language = "", wake = ""
    var languageNote: Phrase? { didSet { appWindow.model.objectWillChange.send() } }
    var hasCaptions = false

    func applicationDidFinishLaunching(_: Notification) {
        if Moving.toApplications() { return NSApp.terminate(nil) }
        settings.news = Moving.replaceOld() ?? settings.news
        do { try permissions.start() } catch {
            if case HookServer.Problem.running = error { log("already running") } else {
                let alert = NSAlert()
                (alert.messageText, alert.informativeText) = (shown("Hey Claude cannot start"), shown("It cannot write into its folder: \(Settings.folder.path)"))
                NSApp.activate()
                alert.runModal()
            }
            return NSApp.terminate(nil)
        }
        DispatchQueue.global().async { Installer.tidy() }
        connect()
        if settings.isSetUp { return begin() }
        if settings.setupStep > 2, !settings.isWithoutFolder { begin() }  // macOS wanted to open the app again in the middle of it
        useShortcuts()
        keys.set(.talk, on: true)  // so that it is not dead when somebody closes the setup
        appWindow.showSetup(at: settings.setupStep)
    }

    private func connect() {
        permissions.onChange = { [weak self] in self?.askPermission() }
        permissions.onPrompt = { [weak self] in await self?.prompted($0) }
        permissions.isLocked = { [weak self] in self?.isShutOut ?? false }
        permissions.onLocked = { [weak self] in self?.lockedOutAt = self?.now; self?.log("the Mac is locked, so nobody can say yes") }
        permissions.isWide = { [weak self] in self?.settings.permissions != "manual" && self?.behind.jobs.isEmpty != false }
        permissions.hasOthers = { [weak self] in self?.behind.jobs.isEmpty == false }
        permissions.onOption = { [weak self] words, answer in self?.option(words, answer: answer) }
        popup.press = { [weak self] in self?.press($0) }
        sign.bubble = { [weak self] in self.flatMap { app in app.popup.place.map { ($0, app.popup.line) } } }
        sign.middle = { [weak self] in self?.popup.spot }
        sign.stop = { [weak self] id in self?.stopBehind(id) }
        sign.placed = { [weak self] in self?.settings.set("sign_place", $0) }
        popup.talk = { [weak self] in self?.log("clicked"); self?.called() }
        session.onSaid = { [weak self] byClaude, text in MainActor.assumeIsolated { self?.heard(byClaude, text) } }
        session.onReport = { [weak self] text in MainActor.assumeIsolated { self?.wrote(text) } }
        session.onLimit = { [weak self] in self?.reachedLimit($0) ?? false }
        session.onLater = { [weak self] in self?.endsLater() }
        session.onBegan = { [weak self] in self?.wentBehind($0, $1) }
        session.onEnded = { [weak self] in self?.endedBehind($0, $1) }
        session.onStep = { [weak self] in if self?.stepName.isEmpty == true { self?.stepName = $0 } }
        session.onDoing = { [weak self] in if self?.popup.doing != $0 { self?.popup.doing = $0 } }
        session.onEcho = { [weak self] in self?.gotEcho() }
        session.onOwnTurn = { [weak self] in self?.noteAtWork = true }
        session.onJob = { [weak self] text in MainActor.assumeIsolated { self?.gotJob(text) } }
        session.onTurn = { [weak self] in MainActor.assumeIsolated { self?.hasTurned = true; self?.joined = false; self?.waiting = nil } }
        session.onJoined = { [weak self] in if self?.job.isOpen == true { self?.joined = true } }
        session.onWaits = { [weak self] in self?.gotNext($0) }
        session.onCut = { [weak self] in MainActor.assumeIsolated { self?.wasCut() } }
        session.onProblem = { [weak self] text in MainActor.assumeIsolated { self?.tell(text, more: .show) } }
        microphone.onCall = { [weak self] in MainActor.assumeIsolated { self?.nameHeard() } }
        microphone.onSure = { [weak self] sure in MainActor.assumeIsolated { self?.log("like its name: \((sure * 1_000).rounded().formatted()) of 1000") } }
        microphone.onRefused = { [weak self] sure in MainActor.assumeIsolated { self?.log("like its name, but it was not: \((sure * 100).rounded().formatted())%") } }
        microphone.onLevel = { [weak self] level in MainActor.assumeIsolated { self?.popup.trail.hear(Double(level)) } }
        microphone.onSound = { [weak self] sound, likeness in DispatchQueue.main.async { MainActor.assumeIsolated { self?.listener.hear(sound, likeness); self?.overheard.hear(sound) } } }
        overheard.onLost = { [weak self] in self?.gotLost($0) }
        microphone.voice = callSound
        callSound.onSound = { [weak self] sound in DispatchQueue.main.async { MainActor.assumeIsolated { self?.captions.hear(sound); self?.trimSound(sound) } } }
        listener.onWords = { [weak self] in self?.answered(inWords: $0, isNo: $1) }
        listener.onPlayed = { [weak self] in self?.log("not from you: \($0)") }
        menuBar.openSettings = { [weak self] in self?.appWindow.showSettings() }
    }

    /// Everything that listens and works. In the setup it only starts once all is allowed.
    func begin() {
        guard !hasBegun else { return }
        hasBegun = true
        settings.news = settings.news ?? alarms.news
        session.start()
        tellLost()
        menuBar.isPaused = false
        menuBar.switches = [pauseSwitch, Login.toggle { [weak self] in self?.tell($0) }] + Access.switches(settings) { [weak self] in self?.accessChanged() }
        useSettings()
        pausedUntil = settings.pausedUntil
        checkOtherApps()
        keys.set(.talk, on: true)
        watchForSleep()
        repeating(0.05) { $0.tick() }
        repeating(1) { controller in
            if controller.settings.reload() { controller.useSettings(); controller.appWindow.model.objectWillChange.send() }
            if let news = controller.settings.news { controller.settings.news = nil; controller.tell(news) }
            OtherApps.look()
            controller.newSounds.follow(OtherApps.media(), at: ProcessInfo.processInfo.systemUptime)
            controller.microphone.playback.follow()
            controller.microphone.music.follow()
            controller.callSound.follow()
            controller.microphone.check()
            controller.checkLock()
            controller.checkOtherApps()
            controller.checkMicrophone()
            controller.checkSpeaker()
            controller.checkPower()
            controller.checkSystemQuestion()
            controller.checkAlarms()
            controller.checkBehind()
            controller.checkOutlook()
        }
        Task {
            if await !microphone.start() { tell("Turn on the microphone for Hey Claude in \(mac: "System Settings")") }
            if !microphone.hasNet, settings.isSetUp, !settings.isPushToTalk { tell("It does not know your voice yet. Learn it in the settings, or use the shortcut") }
        }
        startDictations()
        checkUpdates()
        welcomeVersion()
        checkAccess()
        repeating(60) { $0.checkAccess() }
    }

    /// Opened once more, for example from the Applications folder.
    func applicationShouldHandleReopen(_: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if settings.isSetUp { appWindow.showSettings() } else { appWindow.showSetup(at: appWindow.model.step) }
        return false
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
        if let ends = noteEnds, note != ends.text || ends.isOver() { noteEnds = nil; if note == Self.shared { uncover() } else if note == ends.text { note = nil } }
        if now < callsAgainUntil, state.isReady { callsAgainUntil = 0; log("it is ready again, so the call comes"); called() }
        checkHold()
        if hasBegun, appWindow.model.learning == .listening, flow.isOpen { act(flow.close()) }  // you talk to the page, and not to Claude
        if state.talk == .speaking && !flow.isHushed || listener.isSpeaking { spokeAt = .now } else { quietAt = .now }
        if state.talk == .speaking {
            if -callSpokeAt.timeIntervalSinceNow > 0.3 { startedTalking = tickedAt; log("Claude talks") }
            if -callSpokeAt.timeIntervalSinceNow > 1.2 { isCaptioned = false; if settings.hasLiveWords { captions.begin() } }  // a shorter pause belongs to it
            if -callSpokeAt.timeIntervalSinceNow > 0.5, -saidAt.timeIntervalSinceNow > 1.5 { said = "" }  // the words come a bit later
            callSpokeAt = .now
            if !flow.isSilent { (popup.isFollowing, popup.hasSpoken, heardHimAt) = (true, false, now) }  // else you called it, and want to talk
            if settings.hasLiveWords, said.isEmpty, now - startedTalking > 1.8, !captions.text.isEmpty, !isCaptioned {
                isCaptioned = true  // usually its text is there by then
                log("captions")
            }
        } else if -callSpokeAt.timeIntervalSinceNow > 1 { captions.end() }
        listener.check()
        microphone.isComparing = listener.isListening
        let isVoice = microphone.isVoice && -spokeAt.timeIntervalSinceNow > 0.8  // else it is Claude's own
        if state.talk == .speaking { talkedAt = now }
        let isAtWork = isAtWork(state)
        job.update(isWorking: isAtWork, talkStart: startedTalking, talkEnd: talkedAt, at: now)
        if job.isOpen, !state.needsClick, flow.isOpen, !flow.isByHand, calledAt < jobAt, !isVoice, state.talk != .speaking { act(flow.close()) }  // from now on only its name
        act(flow.update(talk, isBusy: state.isWorking, isVoice: isVoice, hasJob: job.isOpen && !state.needsClick, isPlaying: microphone.playback.isPlaying && !OtherApps.media().isEmpty && !quieter.isWorking, isTalking: microphone.quietFor < 0.3, begins: startedTalking == tickedAt, at: now))
        if flow.isByHand, isVoice { hold.hasVoice = true }
        if flow.isByHand, microphone.isTalking { unheard.voiceAt = now }  // it is silent then, so that is you
        if flow.isHeld, !flow.isHushed, startedTalking == tickedAt { (unheard.since, unheard.words) = (tickedAt, -saidAt.timeIntervalSinceNow < 1 ? said : "") }  // its words can be there first
        checkSent(state)
        checkAwaited(state)
        checkNeeds()
        keepQuiet()
        if state.talk == .speaking || flow.isHeld { silencer.follow() }
        // Never two voices. And not one while you hold the key: the call takes each pause for the end, and one would hear how it begins to answer.
        // Being silent for good costs nothing while nothing can come: then the tap rests, and is back as soon as he thinks or works.
        let canRest = flow.isSilentUntilCalled && state.talk == .listening && !state.isWorking && now - max(dismissedAt, laterEndedAt) > 15
        silencer.isOn = (flow.isSilent && !canRest || flow.isHeld || listener.isSpeaking || trim.isMuted) && state.talk != .off
        microphone.isTalkedOver = state.talk == .speaking && !silencer.isOn
        if startedTalking == tickedAt { (wasSilent, cameFirst) = (flow.isSilent || flow.isHeld, flow.isSilent && flow.cameFirst) }
        checkPermission(state)
        checkStopping(state)
        keepEars()
        if wasBusy, !isAtWork { workEnded() } else if !wasBusy, isAtWork { workBeganAt = now }
        if wasOff, state.talk != .off { isLate = isAtWork } else if !wasBusy, isAtWork { isLate = false }
        (wasBusy, wasOff) = (isAtWork, state.talk == .off)
        if trim.isOn, relayed == nil, held == nil, state.talk != .speaking, now - talkedAt > 1.5 { trim.over() }
        checkHeld(state)
        checkUntold(state)
        checkLater(state)
        checkUnheard(state)
        checkRelay(state)
        checkTimerWish(state)
        checkScreenQuestion(state)
        checkClick(state)
        checkSoon(state)
        checkUpdate(state)
        checkOffer(state)
        checkTidy(state)
        checkCall(state)
        draw(state)
    }

    func act(_ actions: [Flow.Action]) {
        for action in actions {
            log("\(action)")
            switch action {
            case .startCall: if let limit = session.limitNow { sayLimit(limit) } else { session.startCall() }
            case .hangUp: session.hangUp()
            case .chime: Chime.play(); (popup.isFollowing, popup.hasSpoken) = (false, false)
            case .failed where session.state.needsLogin: session.hangUp(); askToSignIn()
            case .failed: session.hangUp(); tell(session.limit ?? session.state.refusal.map { Phrase(said: $0, french: "Claude Code r\u{E9}pond\u{A0}: \($0)") } ?? "The call did not start. \(settings.howToCall) to try again")
            case .openEars, .closeEars: break  // keepEars does it, and repeats it if a key press got lost
            }
        }
    }

    /// Mutes the call unless it may listen.
    func keepEars() {
        let state = session.state
        guard state.talk != .off, state.talk != .connecting else { overheard.listen(false); return hears(listener.isListening) }
        let open = flow.isOpen && askedAt == nil && !listener.isSpeaking && !isShutOut
        hears(!state.isMuted && open || listener.isListening)
        overheard.listen(open)
        if flow.isHeld, open, !state.isMuted { hold.wasHeard = true }
        guard state.isMuted == open, now - turnedAt > 0.4 else { return }
        turnedAt = now
        session.setMuted(!open)
    }

    private func hears(_ isOn: Bool) { if popup.hears != isOn { popup.hears = isOn } }

    private func obey(_ command: Command) {
        switch command {
        case .stop: stop(isSpoken: true)
        case .stopAll: stopEverything(all: true)
        case .takeBack: takeBack()
        case .dismiss:
            dismiss()
            session.hangUp()  // the voice of the call has heard it too. It says so at length, and then hears nothing for nine minutes, not even its name
        }
    }

    func heard(_ byClaude: Bool, _ text: String) {
        log("\(byClaude ? "Claude" : "You"): \(text)")
        if unheard.letGoAt > 0, !flow.isHeld, !byClaude || text != unheard.words { flow.hearsNew() }
        guard byClaude else {
            popup.yours = text
            if flow.isByHand { hold.hasVoice = true }
            overheard.saidAt = .now
            if Wish(text) == nil, !["claude", "hey claude"].contains(Wish.plain(text)) { saidMoreAt = now; flow.unhush() }
            if let command = Command(text) {
                overheard.begin()
                if TimerWish.isTakenBack(text), timerWish?.handedAt == nil { timerWish = nil }
                return obey(command)
            }
            if TimerWish.isMeant(text) {  // its line can come long after its job. Each job stands for one sentence, or a second equal wish would be lost
                if now - jobAt < 60, TimerWish(text, at: now).isIn(lastJob) { lastJob = "" } else { timerWish = TimerWish(text, at: now, after: timerWish) }
            }
            if Overheard.isDoubtful(text) {
                Task { if let command = await overheard.command() { log("it was: \(command)"); obey(command) } }
            } else { overheard.begin() }
            guard flow.isEcho(text), !popup.hasSpoken else { return }  // "the blue one" can be your answer: then you were heard after it had ended
            log("it heard itself")
            echoes.count += 1
            return act(flow.dismiss(at: now, for: 4))  // better quiet than in a loop
        }
        if held != nil { heldLine = (text, now) } else if Self.isOdd(text) { silenceOdd() }
        if !flow.isSilent { heardLines = heardLines.suffix(9) + [(text, now)] }
        if laterWaits, !flow.isHushed { laterSaid += " " + text }
        let shown = trim.take(text) ?? text
        if !flow.isHushed { (said, saidAt) = (shown, .now) }  // else nobody hears it, so nobody reads it
        if !flow.isHushed, flow.isHeld || unheard.since == startedTalking { unheard.words = text }
        flow.said(text)
    }
}
