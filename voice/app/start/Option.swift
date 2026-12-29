import AppKit

/// One setting as Claude can see and change it, by its name.
@MainActor
struct Option {
    let name: String, about: String, values: String
    let now: () -> String
    /// Gives back what is wrong with it, or nothing.
    let change: (String) -> String?
    var restarts = false  // Claude only reads it when it starts
    var warning: ((String) -> Step?)?  // you have to say yes to it yourself
    var answer: ((String) -> String)?  // instead of "Done", when the rest is up to the user

    static func isOn(_ text: String) -> Bool? { ["on": true, "yes": true, "true": true, "off": false, "no": false, "false": false][text.lowercased()] }
    static func text(_ isOn: Bool) -> String { isOn ? "on" : "off" }
}

/// All of them. Only removing the app is left out: that takes a click.
extension Controller {
    var options: [Option] {
        let settings = settings, model = appWindow.model
        func flip(_ name: String, _ about: String, _ isOn: @escaping () -> Bool, restarts: Bool = false, warning: ((String) -> Step?)? = nil, _ set: @escaping (Bool) -> Void) -> Option {
            Option(name: name, about: about, values: "on, off", now: { Option.text(isOn()) }, change: { Option.isOn($0).map { set($0); return nil } ?? "on or off" }, restarts: restarts, warning: warning)
        }
        func number(_ name: String, _ about: String, _ range: ClosedRange<Double>, isWhole: Bool = false, _ now: @escaping () -> Double) -> Option {
            Option(name: name, about: about, values: "\(range.lowerBound.formatted()) to \(range.upperBound.formatted())", now: { now().formatted(.number.locale(Locale(identifier: "en_US"))) }, change: {
                guard $0.allSatisfy({ $0.isNumber || $0 == "." }), let new = Double($0), range.contains(new), !isWhole || new == new.rounded() else { return "a \(isWhole ? "whole " : "")number from \(range.lowerBound.formatted()) to \(range.upperBound.formatted())" }
                settings.set(name, new)
                return nil
            })
        }
        func choice(_ name: String, _ about: String, _ all: [String], restarts: Bool = false, _ now: @escaping () -> String) -> Option {
            Option(name: name, about: about, values: all.joined(separator: ", "), now: now, change: {
                guard all.contains($0) else { return "one of: \(all.joined(separator: ", "))" }
                settings.set(name, $0)
                return nil
            }, restarts: restarts)
        }
        var all = [
            choice("talk_mode", "how they talk; hands_free: say the name, then talk; push_to_talk: it only listens while they hold the key of shortcut_talk, for loud places", ["hands_free", "push_to_talk"], restarts: true) { settings.talkMode },
            number("listen_seconds", "how long it listens after its name and after an answer; 0 is only after its name", 0...60, isWhole: true) { settings.listenSeconds },
            number("wakes_easily", "how easily its name wakes it; more also means more false alarms; 0.5 is usual", 0...1) { settings.easily },
            number("sound", "how loud the sound is that says it listens; 0 is off", 0...1) { settings.sound },
            choice("language", "the one language you both speak, also for yes and no, stop and dismiss", Words.all.map(\.code), restarts: true) { settings.language },
            flip("popup_at_top", "the pop-up is at the top and not at the bottom", { settings.isPopupAtTop }) { settings.set("popup_at_top", $0) },
            choice("popup_screen", "where the pop-up is; mouse is the screen with the mouse", ["mouse"] + NSScreen.screens.map(\.localizedName)) { settings.popupScreen ?? "mouse" },
            flip("browser", "you can use their browser (Chrome, Arc, Brave, Edge, Vivaldi), with the accounts they are signed in to there; needs the Claude extension", { settings.usesBrowser }, restarts: true) { settings.set("browser", $0) },
            flip("switch_desktops", "a setting of macOS: opening an app goes to the desktop where its window is; without it you cannot reach an app behind one in full screen", { Reach.switchesDesktops }) { Reach.switchesDesktops = $0 },
            flip("live_words", "shows the words while Claude talks", { settings.hasLiveWords }) { settings.set("live_words", $0) },
            flip("acts_itself", "does the simplest things at once on the Mac, without you: pause, play, next, volume, open an app; never with permissions manual", { settings.actsItself }) { settings.set("acts_itself", $0) },
            flip("tells_updates", "asks GitHub once a day for a new version", { settings.tellsUpdates }) { [weak self] in settings.set("tells_updates", $0); self?.checkUpdates() },
            flip("quiet_others", "hooks of other tools that ping when Claude Code is done stay quiet in this app; elsewhere they go on", { settings.quietsOthers }, restarts: true) { settings.set("quiet_others", $0) },
            choice("model", "which Claude works", Model.models.map(\.value), restarts: true) { model.model },
            choice("effort", "how long it thinks; low is the quickest", ["low", "medium", "high"], restarts: true) { settings.effort },
            flip("show_in_app", "the hidden session also shows in the Claude app", { settings.showsSession }, restarts: true, warning: { Option.isOn($0) == true ? Step(title: "show this session in the Claude app", detail: "Whoever is signed in there with your account can then follow and steer it") : nil }) { settings.set("show_in_app", $0) },
        ]
        all.append(Option(name: "wake", about: "its name; the longer one is safer, and has to be learned first with: open learn_hey_claude", values: "claude, hey-claude", now: { settings.wake }, change: {
            guard ["claude", "hey-claude"].contains($0) else { return "one of: claude, hey-claude" }
            guard $0 == "claude" || settings.knowsLongName else { return "learned first. Run: open learn_hey_claude, and tell the user to say it ten times" }
            settings.set("wake", $0)
            return nil
        }, restarts: true))
        all.append(Option(name: "permissions", about: "how much it asks before changes: manual asks every time, auto lets Claude judge, never does not ask", values: "manual, auto, never",
            now: { settings.hasFullAccess ? "never" : settings.permissions }, change: {
                guard let new = ["manual": "manual", "auto": "auto", "never": "bypassPermissions"][$0] else { return "one of: manual, auto, never" }
                settings.set("permissions", new)
                return nil
            }, restarts: true, warning: { value in
                if value == "never" { return Step(title: "get full access and never ask you again. That can be dangerous, and is your responsibility", detail: "I can then delete files, run commands and send things in your name. Claude Code advises it only for a Mac that can easily be restored. Your yes counts for its own warning too") }
                return value == "auto" && settings.permissions == "manual" ? Step(title: "decide myself what to ask you", detail: "Until now you are asked before every change") : nil
            }))
        all.append(Option(name: "while_locked", about: "also works while the Mac is locked", values: "on, off", now: { Option.text(settings.whileLocked) },
            change: { Option.isOn($0).map { settings.whileLocked = $0; return nil } ?? "on or off" }, restarts: true,
            warning: { Option.isOn($0) == true ? Step(title: "take work while this Mac is locked, from anyone near it", detail: "Anyone near your Mac can then give it work by voice, without your password") : nil }))
        all.append(Option(name: "folder", about: "where Claude works", values: "a folder that exists", now: { settings.folder }, change: {
            let path = ($0 as NSString).expandingTildeInPath
            var isFolder: ObjCBool = false
            guard path.hasPrefix("/"), FileManager.default.fileExists(atPath: path, isDirectory: &isFolder), isFolder.boolValue else { return "a folder that exists" }
            settings.set("folder", path)
            return nil
        }, restarts: true))
        all.append(Option(name: "apps", about: "apps that are asked for together, so that one yes lasts for the day", values: "names with commas between them, or none", now: { settings.apps.isEmpty ? "none" : settings.apps.joined(separator: ", ") }, change: {
            let names = $0 == "none" ? [] : $0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            guard names.count <= 12, names.allSatisfy({ $0.count < 40 }) else { return "up to 12 names of apps" }
            settings.set("apps", names)
            return nil
        }, restarts: true))
        all.append(Option(name: "way", about: "the quickest steps that worked in an app, so that you know them from the start", values: "\'App: steps\' in single quotes, or \'App: forget\'", now: { let apps = Set(Ways.all.keys).union(Ways.learnedApps).sorted(); return apps.isEmpty ? "none" : "known for \(apps.joined(separator: ", "))" }, change: { Ways.learn($0) }))
        for key in HotKeys.Key.allCases {
            all.append(Option(name: "shortcut_\(key.name)", about: "the keys for \(key.name)", values: "like \(key.usual), double command for two taps, or off", now: { [weak self] in self?.keys.shortcuts[key] == nil ? "off" : settings.shortcuts[key.name].flatMap { Shortcut($0) == nil ? nil : $0 } ?? key.usual }, change: { [weak self] text in
                if text == "off", key == .talk, settings.isPushToTalk { return "a key, because push to talk needs one" }
                if text != "off" {
                    guard let new = Shortcut(text) else { return "like option+c, or off" }
                    if let other = self?.keys.shortcuts.first(where: { $0.key != key && $0.value == new })?.key { return "another one: that is already the one for \(other.name)" }
                }
                settings.set("shortcuts", settings.shortcuts.merging([key.name: text]) { $1 })
                return nil
            }))
        }
        let microphones = model.microphones
        all.append(Option(name: "microphone", about: "for the whole Mac", values: microphones.map(\.title).joined(separator: ", "), now: { microphones.first { $0.value == model.microphone }?.title ?? "unknown" }, change: { name in
            guard let new = microphones.first(where: { $0.title.lowercased() == name.lowercased() }) else { return "one of: \(microphones.map(\.title).joined(separator: ", "))" }
            model.use(microphone: new.value)
            return model.microphone == new.value ? nil : "one that macOS accepts"
        }))
        let login = Login.toggle { [weak self] in self?.tell($0) }
        all.append(Option(name: "start_at_login", about: "starts when you log in", values: "on, off", now: { Option.text(login.isOn()) }, change: {
            guard let new = Option.isOn($0) else { return "on or off" }
            if new != login.isOn() { login.turn() }
            return new == login.isOn() ? nil : "allowed in System Settings first, under Login Items"
        }))
        all.append(Option(name: "pause", about: "hears nothing for some time, not even its name; only a click in the menu or in the settings ends it earlier", values: "on for an hour, off, minutes from 1 to 1440, or a time like 08:00",
            now: { [weak self] in (self?.pausesSoon.map(\.end) ?? self?.pausedUntil).map { "until \(Pause.text($0))" } ?? "off" }, change: { [weak self] in
                guard let new = Pause($0) else { return "on, off, minutes from 1 to 1440, or a time like 08:00" }
                self?.pausesSoon = new
                return nil
            }))
        all.append(Option(name: "start_fresh", about: "forgets the earlier talks, this one too", values: "now", now: { "" }, change: { [weak self] in
            guard $0 == "now" else { return "now" }
            self?.startsFresh = true
            return nil
        }, restarts: true))
        all.append(Option(name: "mac_access", about: "what macOS allows you here; one of the names opens the right switch or question on their screen, and only they can turn it on; apps is seeing, clicking and typing in apps, files is all their files, sound is the sound of other apps", values: Permit.allCases.map(\.rawValue).joined(separator: ", "), now: { Permit.told }, change: { [weak self] name in
            guard let permit = Permit(rawValue: name) else { return "one of: \(Permit.allCases.map(\.rawValue).joined(separator: ", "))" }
            guard permit.state != .on else { return "one that is off, and \(name) is on already" }
            guard !Lock.isOn else { return "done while the Mac is unlocked" }
            Task { await permit.ask() }
            self?.lookOften()
            return nil
        }, answer: { name in
            Permit(rawValue: name).map { $0.state == .notAsked && !MacAccess.allCases.map(\.permit).contains($0) } == true
                ? "macOS asks them on the screen now. Nothing is allowed until they answer, so tell them in one sentence to choose Allow there."
                : "The right list is open on their screen. Nothing is allowed yet, and only they can do it: tell them in one sentence to turn on Hey Claude there."
        }))
        all.append(Option(name: "update", about: "installs a newer version of Hey Claude, only when they ask for it; their settings, voice and permissions stay", values: "now, later (tells them again tomorrow), skip (not this version)", now: {
            let mine = "version \(Updates.version)"
            return switch Updates.shared.known { case .newest: mine + ", the newest"; case .newer(let new): mine + ", and \(new) is there"; case .unknown: mine + ", and GitHub did not say whether there is a newer one" }
        }, change: { [weak self] in
            switch $0 {
            case "now": if case .newer = Updates.shared.known { self?.startUpdate() }
            case "later": self?.answerOffer(.later)
            case "skip": self?.answerOffer(.skip)
            default: return "now, later or skip"
            }
            return nil
        }, answer: {
            if $0 != "now", case .newer(let version) = Updates.shared.known { return $0 == "skip" ? "Version \(version) is left out. They are told of the one after it." : "They are told of version \(version) again tomorrow." }
            return switch Updates.shared.known {
            case .newest: "This is the newest version already, so nothing was installed."
            case .unknown: "GitHub did not answer, so nothing was installed. Tell them to try it later."
            case .newer(let version): Installer.canUpdate ? "Version \(version) is being downloaded. Once this talk is over, the app closes and opens again by itself. Tell them that in one sentence." : "This copy cannot update itself. The page with version \(version) is open in their browser. Tell them that."
            }
        }))
        all.append(Option(name: "open", about: "opens a window: the settings, where it learns the voice, what macOS allows it, the setup once more, or your own hidden screen", values: "settings, learn_voice, learn_hey_claude, mac_permissions, setup, claude_screen", now: { "" }, change: { [weak self] in
            switch $0 {
            case "settings": self?.appWindow.showSettings()
            case "mac_permissions": self?.appWindow.showMacAccess()
            case "setup": self?.appWindow.showSetup(at: 1)
            case "claude_screen": self?.window.show()
            case "learn_voice": self?.appWindow.showLearning()
            case "learn_hey_claude":
                guard self?.microphone.hasNet == true else { return "learn_voice first, because it needs that" }
                self?.appWindow.showLearning(long: true)
            default: return "one of: settings, learn_voice, learn_hey_claude, mac_permissions, setup, claude_screen"
            }
            return nil
        }))
        all.append(timer)
        return all
    }
}
