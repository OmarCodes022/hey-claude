import AppKit
import AVFoundation
import Carbon.HIToolbox
import CoreAudio

/// What the windows show and change. Everything is kept in the settings file, so that it is the same as writing it there.
@MainActor
final class Model: ObservableObject {
    unowned let app: Controller
    var settings: Settings { app.settings }

    @Published var page = 0
    @Published var step = 0 { didSet { if step != oldValue, step > 0, !settings.isSetUp { settings.set("set_up", false); settings.set("setup_step", step) } } }
    var cameByItself: Set<MacAccess> = []
    @Published var hasGiven = false  // pressed the button for access to the Mac
    @Published var level = 0.0  // of the microphone
    @Published var score = 0.0  // how much the last sound was like the name
    @Published var waitsFor: HotKeys.Key?  // a new shortcut
    @Published var problem = ""  // in the language of the app, with that shortcut
    @Published var update: Phrase = ""
    @Published var report: String?
    @Published var checks = Checks()
    @Published var isChecking = false
    @Published var isStarting = false
    @Published var asksForFolder = false  // Claude has a question about it that only a person can answer
    @Published var learning = Learning.off
    @Published var words: [[Float]] = []  // the recordings, only here
    @Published var learnHint = ""
    var learnRun = 0, heardWordAt = 0.0, refusals = 0
    @Published var learnsLong = false  // "Hey Claude", and not "Claude"
    var learnsName: String { learnsLong ? "Hey Claude" : "Claude" }
    @Published var tried = 0  // heard its name, heard you, answered
    var triedAt = 0.0
    private var agrees: ((Settings) -> Bool)?
    private var monitor: Any?, tap = DoubleTap()
    private var timer: Timer?

    init(app: Controller) { self.app = app }

    var isOpen = false {
        didSet {
            timer?.invalidate()
            app.microphone.onScore = isOpen ? { [weak self] score in MainActor.assumeIsolated { self?.hear(score) } } : nil
            if isOpen { timer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.look() } } } else { stopWaiting(); endLearning(); report = nil }
        }
    }

    private func look() {
        let new = app.popup.trail.level
        if abs(new - level) > 0.01 { level = new }
        if score > 0 { score = max(0, score - 0.02) }
        watchTrying()
        watchLearning()
    }
    private func hear(_ new: Float) { score = max(score, Double(new)) }

    /// restart: Claude only reads it when it starts.
    func set(_ key: String, _ value: Any?, restart: Bool = false) {
        settings.set(key, value)
        app.useSettings()
        if key == "tells_updates" { app.checkUpdates() }
        objectWillChange.send()
        guard restart, app.hasBegun else { return }
        if app.session.state.isWorking || app.job.isOpen || !app.behind.jobs.isEmpty { app.restartsSoon = true } else { app.restartsForYou = true; app.session.restart() }  // work goes first
    }

    // The line of the name is where the dot is: this is how sure it has to be, on the same scale.
    var easily: Double { settings.easily }
    /// The score as the slider shows it. Passing the dot means that it would wake up.
    var heardAt: Double {
        let sure = Double(app.microphone.sure)
        return score >= sure ? easily + (1 - easily) * (score - sure) / max(0.01, 1 - sure) : easily * score / sure
    }

    func talk(_ mode: String) {
        guard mode != settings.talkMode else { return }
        set("talk_mode", mode, restart: true)
    }

    // Microphones. The call uses the one of the Mac, so that is what changes.

    var microphones: [(value: String, title: String)] {
        let devices: [AudioObjectID] = OtherApps.list(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDevices)
        return devices.compactMap { device in
            let streams: [AudioStreamID] = OtherApps.list(device, kAudioDevicePropertyStreams, kAudioObjectPropertyScopeInput)
            let name = OtherApps.text(device, kAudioObjectPropertyName)
            return streams.isEmpty || name.isEmpty || name.hasPrefix("CADefaultDevice") || name.hasPrefix("Hey Claude") ? nil : (String(device), name.replacingOccurrences(of: " Microphone", with: ""))
        }
    }
    var microphone: String { String(OtherApps.value(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultInputDevice) ?? AudioObjectID(0)) }
    func use(microphone: String) {
        guard var device = AudioObjectID(microphone) else { return }
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultInputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, UInt32(MemoryLayout<AudioObjectID>.size), &device)
        objectWillChange.send()
    }

    // Shortcuts

    func label(_ key: HotKeys.Key) -> String? { app.keys.shortcuts[key]?.name.text }

    func wait(for key: HotKeys.Key) {
        if waitsFor == key { return stopWaiting() }
        stopWaiting()
        (waitsFor, problem) = (key, "")
        app.keys.rest(true)
        tap = DoubleTap()
        _ = tap.look(0, keys: 0, at: 0)  // nothing is down
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged, .leftMouseDown]) { [weak self] event in
            MainActor.assumeIsolated {
                guard let self, self.waitsFor != nil else { return event }
                if event.type == .leftMouseDown { DispatchQueue.main.async { self.stopWaiting() }; return event }
                if event.type == .flagsChanged { self.tapped(event.modifierFlags, at: event.timestamp); return event }
                self.pressed(event.keyCode, event.modifierFlags, event.charactersIgnoringModifiers ?? "")
                return nil
            }
        }
    }

    func pressed(_ code: UInt16, _ flags: NSEvent.ModifierFlags, _ typed: String) {
        guard let key = waitsFor else { return }
        let isPlain = flags.isDisjoint(with: [.control, .option, .command, .shift])
        tap = DoubleTap()  // a key belongs to no double tap
        take(code == 51 && isPlain ? "off" : Shortcut.text(code: Int(code), control: flags.contains(.control), option: flags.contains(.option), shift: flags.contains(.shift), command: flags.contains(.command), typed: typed), for: key, withCommand: flags.contains(.command) && flags.isDisjoint(with: [.control, .option]))
    }

    /// Command, Option or Control, tapped twice.
    func tapped(_ flags: NSEvent.ModifierFlags, at time: Double) {
        let all: [(NSEvent.ModifierFlags, Int)] = [(.command, cmdKey), (.option, optionKey), (.control, controlKey), (.shift, shiftKey)]
        let event = tap.look(all.reduce(0) { flags.contains($1.0) ? $0 | $1.1 : $0 }, keys: 0, at: time)
        if let key = waitsFor, case .up(let kind, isShort: true) = event { take(Shortcut.text(double: kind), for: key) }
    }

    private func take(_ text: String, for key: HotKeys.Key, withCommand: Bool = false) {
        if text == "off", key == .talk, settings.isPushToTalk { return problem = shown("Push to talk needs this one") }
        if text != "off" {
            guard let new = Shortcut(text) else { return problem = shown(withCommand ? "Every app needs that one. Add Control or Option to it" : "Add Control or Option to it") }
            if let other = app.keys.shortcuts.first(where: { $0.key != key && $0.value == new })?.key { return problem = shown("That is already the one for \(other.words)") }
        }
        var all = settings.shortcuts
        all[key.name] = text
        stopWaiting()
        set("shortcuts", all)
    }

    func stopWaiting() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        guard waitsFor != nil else { return }
        (waitsFor, problem) = (nil, "")
        app.keys.rest(false)
    }

    // Claude

    static let models = [(value: "sonnet", title: "Sonnet"), (value: "opus", title: "Opus"), (value: "haiku", title: "Haiku")]
    /// "claude-sonnet-5-6" is a Sonnet too.
    var model: String { Self.models.first { settings.model.contains($0.value) }?.value ?? settings.model }

    func chooseFolder() {
        let panel = NSOpenPanel()
        (panel.canChooseFiles, panel.canChooseDirectories, panel.canCreateDirectories) = (false, true, true)
        panel.directoryURL = URL(fileURLWithPath: settings.folder)
        panel.prompt = shown("Work here")
        if panel.runModal() == .OK, let url = panel.url { set("folder", url.path, restart: true) }
    }

    func ask(_ permissions: String) {
        guard permissions != settings.permissions else { return }
        if permissions == "bypassPermissions" { guard agreesFull(settings) else { return } }
        set("permissions", permissions)
        if app.hasBegun { app.accessChanged() }
    }

    /// Another one in tests, because it waits for a click.
    var agreesFull: (Settings) -> Bool { get { agrees ?? Access.agreesFull } set { agrees = newValue } }

    /// An open call only waits for more to do, so it ends for this. Work goes on, and then the list comes as soon as it is done.
    func openLockedSwitch(since start: Double? = nil) {
        let session = app.session, state = session.state
        guard state.isReady, !state.isWorking, state.talk == .off else {
            if start == nil, state.isWorking { app.tell("It opens as soon as Claude is done", until: { !session.state.isWorking }) }
            if !state.isWorking, state.talk != .off, !session.hasHungUp { app.act(app.flow.close()); session.hangUp() }
            let start = start ?? app.now
            guard app.now - start < 90 else { return app.tell("Claude is still busy. Try again later") }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in if self?.isOpen == true { self?.openLockedSwitch(since: start) } }
            return
        }
        app.window.showLockedSwitch { [weak self] in
            guard let self, settings.isLockedAllowed != $0 else { return }
            settings.isLockedAllowed = $0
            objectWillChange.send()
        }
    }

    func work(whileLocked: Bool) {
        if whileLocked { guard Access.agreesLocked() else { return } }
        set("while_locked", whileLocked, restart: true)
    }

    /// The longer name has to be learned first, and that needs the short one.
    func call(it wake: String) {
        guard wake != "claude", !settings.knowsLongName else { return set("wake", wake, restart: true) }
        app.appWindow.showLearning(long: app.microphone.hasNet)
    }

    func startFresh() {
        guard Access.agreesFresh() else { return }
        if app.hasBegun { app.session.startFresh() } else { settings.session = nil }
        objectWillChange.send()
    }

    // Help

    var isUpdating: Bool { switch app.update { case .loading, .ready: true; default: false } }
    var hasNewer: Bool { if case .newer = Updates.shared.known { !isUpdating && !update.isEmpty } else { false } }
    var updateText: Phrase {
        switch app.update {
        case .no: update
        case .loading(let done): done > 0 ? "Downloading, \(Int(done * 100))%" : "Looking"
        case .ready: "Ready. It opens again as soon as Claude is done"
        case .failed(let why): why
        }
    }

    func lookForUpdates() {
        guard !isUpdating else { return }
        app.update = .no
        update = "Looking"
        Task {
            switch await Updates.shared.look() {
            case .newest: update = "You have the newest version"
            case .newer(let version): update = "Version \(version) is there"
            case .unknown: update = "No answer. There may be no release yet"
            }
        }
    }

    func makeReport() {
        report = shown("Collecting")
        Task { report = Report.make(settings, claude: await Checks.claudeVersion() ?? shown("not found")) }
    }

    func reportBug() {
        Task { NSWorkspace.shared.open(Report.issue(claude: await Checks.claudeVersion() ?? shown("not found"))) }
    }

    func removeEverything() {
        let alert = NSAlert()
        (alert.messageText, alert.informativeText) = (shown("Remove Hey Claude?"), shown("The app, its settings, its log and the sound of your voice go to the Trash. What Claude made for you stays."))
        alert.addButton(withTitle: shown("Remove"))
        alert.addButton(withTitle: shown("Cancel"))
        if alert.runModal() == .alertFirstButtonReturn { Removal.run() }
    }
}
