import AppKit
import AVFoundation
import ServiceManagement

/// What the setup does.
extension Model {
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

    /// Starts Claude in its folder. The window in which it asks opens by itself.
    func trustFolder() {
        // Never asking is what is chosen at first, so here somebody has to say yes to it. That also answers the warning of Claude Code.
        if settings.hasFullAccess, !app.hasBegun, !agreesFull(settings) { settings.set("permissions", "auto") }
        if settings.isWithoutFolder { settings.set("folder", NSHomeDirectory() + "/Claude Voice") }
        try? FileManager.default.createDirectory(atPath: settings.folder, withIntermediateDirectories: true)
        isStarting = true
        if !settings.isSetUp {
            settings.set("permissions", settings.permissions)  // what was shown is what counts from now on
            settings.set("set_up", false)  // so that it comes again if you close it now
        }
        app.begin()
        app.session.retry()
    }

    /// Claude shows its prompt, so it has accepted the folder.
    var isTrusted: Bool { app.hasBegun && app.session.state.isReady }

    // One real request

    func beginTrying() { (tried, triedAt, app.popup.yours) = (0, app.now, "") }

    func watchTrying() {
        let new = app.calledAt < triedAt ? 0 : app.popup.yours.isEmpty ? 1 : app.saidAt.timeIntervalSinceNow > triedAt - app.now ? 3 : 2
        if new > tried { tried = new }
        if step == 3 { objectWillChange.send() }  // what you allow changes outside of the app
    }

    func finishSetup() {
        settings.set("set_up", true)
        app.begin()
        app.appWindow.close()
    }
}
