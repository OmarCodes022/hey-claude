import AppKit
import ServiceManagement

/// What the setup does.
extension Model {
    /// Apps on other desktops and the browser are on for everybody, without a question. Whoever runs the setup once more keeps what they chose.
    func applyReach() {
        guard !settings.isSetUp else { return }
        Reach.switchesDesktops = true
        if Reach.anyBrowser != nil { set("browser", true, restart: Reach.hasExtension == true) }
    }

    func check() {
        guard !isChecking else { return }
        isChecking = true
        Task { checks = await Checks.run(); isChecking = false }
    }

    /// The one of the Mac, if the app knows it. Only until somebody chose one.
    func guessLanguage() {
        guard !settings.hasLanguage, let mine = Locale.preferredLanguages.first?.prefix(2), mine != "en", Words.all.contains(where: { $0.code == mine }) else { return }
        set("language", String(mine))
    }

    /// It is on from the beginning. The switch is right there, and it never comes back on by itself.
    func startAtLogin() {
        guard !settings.isSetUp, SMAppService.mainApp.status == .notRegistered || SMAppService.mainApp.status == .notFound else { return }
        do { try SMAppService.mainApp.register() } catch { app.log("no start at login: \(error.localizedDescription)") }
    }

    /// Claude Code opens Anthropic's page for it. Nothing of that goes through this app.
    func signIn() {
        checks.login.detail = "Finish it in your browser"
        Task { _ = await Checks.signIn(); check() }
    }

    /// The button is the yes, also to the warning of Claude Code, which stands right below it.
    func giveAccess() {
        hasGiven = true
        if isFirst { (settings.hasFullAccess, settings.agreedAt) = (true, .now) }  // the others only want the switch
        MacAccess.allCases.first { !$0.isAllowed }?.ask()
    }

    /// One is on, so here is the next. Each list comes by itself only once, and after that only with the button.
    func openNextByItself() {
        guard hasGiven, let next = MacAccess.allCases.first(where: { !$0.isAllowed }), cameByItself.insert(next).inserted else { return }
        next.ask()
    }

    /// Nothing is skipped the first time. Whoever has used the app before is held up by nothing.
    var isFirst: Bool { !settings.isSetUp }

    /// What is not there yet. Whoever has turned the browser off after the setup does not need its extension.
    var missingNeeds: [Need] {
        let now = AccessState.shared.now
        return Need.allCases.filter { need in
            switch need {
            case .apps, .files, .screen, .microphone, .sound: !now.isOn(Permit(rawValue: need.rawValue)!)
            case .browser: now.needsExtension && (isFirst || settings.usesBrowser)
            case .voice: !canBeCalled
            }
        }
    }
    /// The first page with something on it that it cannot work without.
    var missingStep: Int? { [missingNeeds.first?.step, lacksAllow ? 3 : nil].compactMap { $0 }.min() }
    var lacksAllow: Bool { missingNeeds.contains { $0.step == 3 } || !app.hasBegun || app.session.wasRefused }

    /// Going on is the yes to working without asking, which stands right above the button. Whoever has used the app before keeps what they had.
    func leaveAccess() {
        if isFirst { (settings.hasFullAccess, settings.agreedAt) = (true, .now) }
        goOn()
    }

    func leaveAllow() {
        applyReach()
        app.checkAccess()
        Task { await app.microphone.start() }  // it may have been refused when Claude began
        goOn()
    }

    /// macOS only tells an app about some switches when it starts. It comes back at this step.
    private func goOn() {
        step += 1
        if isFirst, MacAccess.needsNewStart { Moving.openAgain() }
    }

    /// Where Claude works, for somebody new. Whoever still has the one with the old name keeps it, with everything in it.
    static var newFolder: String {
        let old = NSHomeDirectory() + "/Claude Voice"
        return FileManager.default.fileExists(atPath: old) ? old : NSHomeDirectory() + "/Hey Claude"
    }

    /// Nobody has to press anything for the folder. But one thing after the other: starting Claude also asks for the microphone.
    func trustByItself() {
        guard isFirst, !isStarting, !isTrusted, Permit.microphone.state == .on, Permit.sound.state == .on else { return }
        trustFolder()
    }

    /// The question on the screen is one that the app answers: about its own empty folder, or the one that was agreed to before.
    var answersItself: Bool {
        if app.now - app.clickAnsweredAt < 5 { return true }  // it takes a moment until it is gone
        guard let question = ScreenQuestion(app.session.lines) else { return false }
        return question.isWarning || question.isPlainFolder && settings.isOwnEmptyFolder(question.folder!)
    }

    /// Starts Claude in its folder. When it has a question that is up to you, its window opens by itself.
    func trustFolder() {
        // Never asking is what is chosen at first, so here somebody has to say yes to it. That also answers the warning of Claude Code.
        if settings.hasFullAccess, !app.hasBegun, !settings.hasJustAgreed, !agreesFull(settings) { settings.set("permissions", "auto") }
        if settings.isWithoutFolder {
            settings.set("folder", Self.newFolder)
            if (try? FileManager.default.attributesOfItem(atPath: settings.folder)) == nil { settings.set("made_folder", settings.folder) }  // there was none, not even a link to one
        }
        try? FileManager.default.createDirectory(atPath: settings.folder, withIntermediateDirectories: true)
        isStarting = true
        if !settings.isSetUp {
            settings.set("permissions", settings.permissions)  // what was shown is what counts from now on
            settings.set("set_up", false)  // so that it comes again if you close it now
        }
        app.begin()
        app.session.retry()
        app.session.askAgain()
    }

    /// Claude shows its prompt, so it has accepted the folder.
    var isTrusted: Bool { app.hasBegun && app.session.state.isReady }

    /// What to do right now, because the first time nobody knows that there is a sound to wait for.
    var tryHint: String {
        if tried > 0 { return tried == 1 ? "Now ask your question" : tried == 2 ? "It thinks" : "That is how it works" }
        if app.calledAt >= triedAt { return app.flow.isOpen ? "Wait for the sound" : "I heard no question. Try again" }
        return "Watch the pop-up on your screen"
    }
    /// The folder was refused, so nothing goes on by itself.
    var saidNo: Bool { !settings.isSetUp && app.session.wasRefused }

    // One real request

    func beginTrying() { (tried, triedAt, app.popup.yours) = (0, app.now, "") }

    func watchTrying() {
        let hearsYou = app.popup.hears || app.saidAt.timeIntervalSinceNow > triedAt - app.now
        let new = app.calledAt < triedAt || tried == 0 && !hearsYou && app.popup.yours.isEmpty ? 0 : app.popup.yours.isEmpty ? 1 : app.saidAt.timeIntervalSinceNow > triedAt - app.now ? 3 : 2
        if new > tried { tried = new }
        if step == 3 { objectWillChange.send() }  // what you allow changes outside of the app
    }

    func finishSetup() {
        AccessState.shared.refresh()
        if isFirst, let missingStep { return step = missingStep }  // it was turned off again meanwhile
        settings.set("set_up", true)
        settings.set("setup_step", nil)
        settings.set("last_version", Updates.version)
        settings.set("asked_needs", Need.allCases.map(\.rawValue))
        if !app.microphone.hasNet, !settings.isPushToTalk { app.tell("It does not know your voice yet. Learn it in the settings, or press \(settings.talkKey)") }
        app.begin()
        app.appWindow.close()
        if MacAccess.needsNewStart, !app.session.state.isWorking, !app.job.isOpen { Moving.openAgain() }  // work goes first
    }
}
