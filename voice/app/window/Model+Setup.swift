import AppKit
import AVFoundation
import ServiceManagement

/// What the setup does.
extension Model {
    /// Apps on other desktops and the browser are on for everybody, without a question. Whoever runs the setup once more keeps what they chose.
    func applyReach() {
        guard !settings.isSetUp else { return }
        Reach.switchesDesktops = true
        if Reach.browser != nil { set("browser", true, restart: Reach.hasExtension == true) }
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
        Task { _ = await Checks.shell("claude auth login", seconds: 300); check() }
    }

    /// The button is the yes, also to the warning of Claude Code, which stands right below it.
    func giveAccess() {
        hasGiven = true
        settings.hasFullAccess = true
        settings.agreedAt = .now
        MacAccess.allCases.first { !$0.isAllowed }?.ask()
    }

    /// One is on, so here is the next. Each list comes by itself only once, and after that only with the button.
    func openNextByItself() {
        guard hasGiven, let next = MacAccess.allCases.first(where: { !$0.isAllowed }), cameByItself.insert(next).inserted else { return }
        next.ask()
    }

    /// Without access, Claude asks before risky things. Whoever has used the app before keeps what they had.
    func leaveAccess() {
        if !settings.isSetUp {
            if MacAccess.missing == 0 { (settings.hasFullAccess, settings.agreedAt) = (true, .now) } else if !hasGiven, !settings.hasJustAgreed { settings.set("permissions", "auto") }
        }
        step += 1
        if MacAccess.needsNewStart { Moving.openAgain() }  // it comes back at this step, and knows the switches
    }

    func allowMicrophone() {
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined else {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!)
            return
        }
        Task { _ = await AVCaptureDevice.requestAccess(for: .audio); objectWillChange.send() }
    }

    /// There is no way to ask for it, only to begin. Then macOS asks.
    func allowSound() {
        hasAskedForSound = true
        Playback.ask()
    }

    /// Where Claude works, for somebody new. Whoever still has the one with the old name keeps it, with everything in it.
    static var newFolder: String {
        let old = NSHomeDirectory() + "/Claude Voice"
        return FileManager.default.fileExists(atPath: old) ? old : NSHomeDirectory() + "/Hey Claude"
    }

    /// Starts Claude in its folder. The window in which it asks opens by itself.
    func trustFolder() {
        // Never asking is what is chosen at first, so here somebody has to say yes to it. That also answers the warning of Claude Code.
        if settings.hasFullAccess, !app.hasBegun, !settings.hasJustAgreed, !agreesFull(settings) { settings.set("permissions", "auto") }
        if settings.isWithoutFolder { settings.set("folder", Self.newFolder) }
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
        settings.set("set_up", true)
        settings.set("setup_step", nil)
        if !app.microphone.hasNet, !settings.isPushToTalk { app.tell("It does not know your voice yet. Learn it in the settings, or press \(settings.talkKey)") }
        app.begin()
        app.appWindow.close()
    }
}
