import Foundation

// Nothing that a person can read may stay English in French. So every text in the code is looked at: it is in the French ones, or it stands where only
// Claude, macOS or the log read it. What is new and in neither fails here.

/// calls: the functions in whose brackets it stands, the nearest last, like "session.note".
struct Literal { let text: String, file: String, line: Int, calls: [String] }

/// All texts of a Swift file, with "{}" for each value in them, and those inside the values too.
func literals(in code: String, of file: String) -> [Literal] {
    var found: [Literal] = []
    let all = Array(code)
    var at = 0, line = 1, calls: [String] = []
    func starts(_ text: String) -> Bool { at + text.count <= all.count && zip(all[at...], text).allSatisfy { $0 == $1 } }
    func step(_ count: Int = 1) { for _ in 0..<count where at < all.count { if all[at] == "\n" { line += 1 }; at += 1 } }
    /// The name right before a bracket.
    func name() -> String { String(all[..<at].reversed().prefix { $0.isLetter || $0.isNumber || "._$".contains($0) }.reversed()) }

    func string() {
        let start = line, isLong = starts("\"\"\"")
        step(isLong ? 3 : 1)
        var text = ""
        while at < all.count, !(isLong ? starts("\"\"\"") : all[at] == "\"") {
            guard all[at] == "\\" else { text.append(all[at]); step(); continue }
            step()
            switch all[at] {
            case "(": text += "{}"; step(); read(until: ")"); step()
            case "u":
                step(2)
                var hex = ""
                while all[at] != "}" { hex.append(all[at]); step() }
                text.unicodeScalars.append(Unicode.Scalar(UInt32(hex, radix: 16)!)!); step()
            case "n": text += "\n"; step()
            case "\n": step(); while all[at] == " " { step() }  // the line goes on
            default: text.append(all[at]); step()
            }
        }
        step(isLong ? 3 : 1)
        if isLong {  // without the space in front of each line
            let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init), space = lines.last!.count
            text = lines.dropFirst().dropLast().map { String($0.dropFirst(space)) }.joined(separator: "\n")
        }
        found.append(Literal(text: text, file: file, line: start, calls: calls))
    }
    func read(until end: Character?) {
        let outside = calls.count
        while at < all.count {
            if starts("//") { while at < all.count, all[at] != "\n" { step() } }
            else if starts("#\"") { step(2); while !starts("\"#") { step() }; step(2) }
            else if starts("#/") { step(2); while !starts("/#") { step() }; step(2) }
            else if all[at] == "\"" { string() }
            else if all[at] == end, calls.count == outside { return }
            else { if all[at] == "(" { calls.append(name()) } else if all[at] == ")" { calls.removeLast() }; step() }
        }
    }
    read(until: nil)
    return found
}

/// Who reads the rest. These files have nothing in them for a person, only for Claude, macOS or the log. In a new file, every text is looked at.
private let notForPeople: Set = [
    "Aside", "Automation", "Briefing", "Chime", "Early", "Hands", "HookServer", "Installer", "Lock", "LockedSwitch", "OtherApps", "Outlook", "Playback", "Reach", "Relay", "SignStack", "Silencer",
    "SoundAccess", "Sounds", "Terminal", "Tidy", "Used", "Ways", "Wishes", "Wishes+English", "Wishes+French", "Words", "Words+English", "Words+French",
]
/// And these functions in all the others.
private let quietCalls: Set = [
    "log", "answer", "Option", "flip", "choice", "number", "note", "contains", "hasPrefix", "hasSuffix", "range", "has", "components", "replacingOccurrences", "appendingPathComponent", "shell", "inPlaces", "forget",
    "type", "Data", "DispatchQueue", "URL", "URLQueryItem", "NSDictionary", "NSDeviceDescriptionKey", "beginActivity", "found", "after", "bool", "keep", "dlsym", "NSClassFromString", "setValue",
]
/// What is left: names of tools, of macOS and of products, and words that the app looks for in the English of others.
private let quietTexts: [String: Set<String>] = [
    "Alarms": ["in the future, exactly like '5m pasta', '1h30m', '7 hours', '18:00 call mum' (a time of the day, never 18h or 6 pm) or, for another day, '2027-01-31 09:00 dentist'. It rings once, never every day",
               "one of at most 100", "saved, and that failed. Tell them that it is not set", "off and one that is set, or off all. Set: {}", "off and only one of these, by its time like 'off {}', or off all: {}"],
    "AppWindow": ["Hey Claude {}"], "Film": ["Claude, "], "FilesList": ["ALL_FILES"], "MenuBar": ["Hey Claude"], "Pause": ["{} min"], "Phrase": ["US"], "Settings": ["Hey Claude"], "Sign": ["{} min", "{} h {} min"],
    "Controller": ["System Settings", "Claude Code r\u{E9}pond\u{A0}: {}", "hey claude"], "Controller+Surroundings": ["HH:mm:ss"],
    "Controller+Wishes": ["The Hey Claude app has just tried this, and cannot tell whether it worked. Look first, and do it only if it has not happened.", "has sent this to the player already", "has done this already, and it worked",
                          "The Hey Claude app {}: {}. For this sentence use no tool, and do it not again. Answer it only with: {}. If you were in the middle of something else, go on with that."],
    "Doing": ["WebSearch", "WebFetch", "Read", "Glob", "Grep", "Write", "Edit", "NotebookEdit", "Bash", "Agent", "Task", "ToolSearch", "query"], "Listener": ["Daniel", "Thomas"], "Report": ["{}: ({} words)", "(something else, {} words)"],
    "MacAccess": ["Full Disk Access", "System & App Protection Override", "Accessibility", "Screen & System Audio Recording", "Bypass System Protections", "Choose Apps", "AllFiles", "ScreenCapture", "/Library/Application Support/com.apple.TCC/TCC.db"],
    "MacNames": ["/System/Applications/System Settings.app/Contents/Resources/InfoPlist.loctable", "System Settings", "CFBundleDisplayName"],
    "Model": ["Hey Claude", "Sonnet", "Opus", "Haiku"], "Model+Setup": ["/Claude Voice", "/Hey Claude"],
    "Moving": ["while kill -0 {} 2>/dev/null; do sleep 0.1; done; exec /usr/bin/open \"$0\""],
    "Notifiers": ["if [ -z \"$CLAUDE_VOICE\" ]; then ", "SubagentStop", "Notification", "PermissionRequest", "tput bel"],
    "Permissions": ["'{}' --hook", "'{}' --settings", "PermissionRequest", "UserPromptSubmit", "PreToolUse", "Bash"],
    "Permit": ["ScreenCapture", "Calendars", "LocationServices", "Accessibility", "AllFiles", "not asked yet"],
    "ScreenQuestion": ["Yes, I accept", "Allow for this session", "Take over the screen?", "Trust this folder?", "Yes, I trust this folder"],
    "Session": ["AskUserQuestion,EnterPlanMode", "press enter to continue"],
    "SettingsView": ["\u{C9}coute", "Hey Claude"], "SetupView": ["Silence", "Arr\u{EA}tez"],
    "Step": ["git status", "git log", "git diff", "git show", "Bash", "run {}", "run exactly {}", "files in {}"],
    "SystemQuestion": ["Height", "Hey Claude", "Don\u{2019}t Allow", "Prompting for access to indirect object ", "AddressBook", "Reminders", "Photos", "MediaLibrary", "Camera", "SpeechRecognition", "AudioCapture", "ScreenCapture", "AppleEvents",
                       "Accessibility", "SystemPolicyDesktopFolder", "SystemPolicyDocumentsFolder", "SystemPolicyDownloadsFolder", "SystemPolicyNetworkVolumes", "SystemPolicyRemovableVolumes", "SystemPolicyAppData"],
    "Transcript": ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"],
    "Updates": ["User-Agent", "Mozilla/5.0", "Accept-Language", "CFBundleShortVersionString"],
]

/// Why somebody could read this one, or nothing.
func isForPeople(_ one: Literal) -> Bool {
    let calls = one.calls.map { String($0.split(separator: ".").last ?? "") }
    if calls.contains("shown") || calls.contains("tell") { return one.text.contains(where: \.isLetter) && quietTexts[one.file]?.contains(one.text) != true }
    let hasWords = one.text.range(of: #"\p{L}{2,}"#, options: .regularExpression) != nil && (one.text.contains(" ") || one.text.first!.isUppercase)
    return hasWords && !notForPeople.contains(one.file) && quietCalls.isDisjoint(with: calls) && !one.calls.contains("session.say") && quietTexts[one.file]?.contains(one.text) != true
        && !(one.file == "Report" && !one.text.contains("{}"))  // how lines of the log look. What a person reads there is in "shown"
}

@MainActor func texts() {
    let folder = URL(fileURLWithPath: "app"), files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)!.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" && $0.deletingLastPathComponent().lastPathComponent != "french" }
    let all = files.flatMap { literals(in: (try? String(contentsOf: $0, encoding: .utf8)) ?? "", of: $0.deletingPathExtension().lastPathComponent) }
    check("the code is there to be read", files.count > 100 && all.count > 2_000)
    for one in all where isForPeople(one) { check("no French for \u{201C}\(one.text)\u{201D}, \(one.file).swift \(one.line)", French.all[one.text] != nil || one.file == "Report" && one.text.contains("Hey Claude {}")) }

    // What is made from names in the code
    let keys = ["space", "return", "delete", "pageup", "pagedown", "home", "end", "up", "down", "left", "right"].map(\.capitalized)
    let names = [Popup.Button.dismiss, .stop, .yes, .no, .show, .signIn, .open, .update, .later, .skip].map(\.rawValue) + HotKeys.Key.allCases.map(\.name) + Permit.small.map(\.rawValue) + keys
    for name in names { check("no French for \(name)", French.all[name] != nil) }

    let used = Set(all.map(\.text)).union(names)
    for (english, french) in French.all {
        check("nothing uses \u{201C}\(english)\u{201D} any more", used.contains(english))
        func holes(_ text: some StringProtocol) -> Int { text.filter { $0 == "{" }.count }
        for form in french.split(separator: "|") { check("each value once: \(french)", holes(form) == holes(english)) }
        check("as in print: \(french)", french.range(of: #" [:?!;%\x{BB}]|\x{AB} |'|\x{2014}"#, options: .regularExpression) == nil && !french.isEmpty)
    }
    let parts = [French.bubble, French.notes, French.questions, French.setup, French.permissions, French.learning, French.settings, French.window].flatMap { $0.map { $0 } }
    for (english, some) in Dictionary(grouping: parts, by: \.key) { check("one English sentence, one French one: \(english)", some.count == 1) }

    // How it is put together
    defer { (Phrase.language, MacNames.languages) = ("en", Locale.preferredLanguages) }
    func french(_ phrase: Phrase) -> String { Phrase.language = "fr"; defer { Phrase.language = "en" }; return phrase.text }
    let evening = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 30, hour: 19, minute: 55))!, name: Phrase = "Say \u{201C}\("Claude")\u{201D}"
    check("a value in a value", french("\(name) to interrupt") == "Dites \u{AB}\u{A0}Claude\u{A0}\u{BB} pour m\u{2019}interrompre" && ("\(name) to interrupt" as Phrase).text == "Say \u{201C}Claude\u{201D} to interrupt")
    check("one and more", french("\(1) can still stop Claude").hasPrefix("1 autorisation peut") && french("\(2) can still stop Claude").hasPrefix("2 autorisations peuvent"))
    check("a time, and the day before it", french("\(time: evening) tomorrow") == "demain 19:55" && french("\(time: evening) on \(day: evening)") == "le 30 d\u{E9}cembre, 19:55")
    let theirs = "Stop"  // the words of somebody else, that happen to be some of ours
    check("words of somebody else stay", french(Phrase(said: theirs)) == "Stop" && french("\u{201C}\(theirs)\u{201D} is done.").contains("Stop"))
    check("without French it is English", french("Something new for \(3)") == "Something new for 3")
    check("the log is English", "\("Your timer for \(length: 300) is over." as Phrase)" == "Your timer for 5 minutes is over." && french("Your timer for \(length: 300) is over.") == "Votre minuteur de 5 minutes est termin\u{E9}.")
    check("the plan", Transcript.limit("You've hit your weekly limit \u{B7} resets Dec 29 at 11pm (Europe/Paris)").map(french)?.hasSuffix("le 29 d\u{E9}cembre \u{E0} 23:00.") == true && Transcript.limit("You've hit your 5-hour limit \u{B7} resets 12am (Europe/Paris)").map(french)?.hasSuffix("\u{E0} 0:00.") == true)
    // macOS has names of its own, in the language of the Mac
    MacNames.languages = ["fr-FR"]
    check("a French Mac", french("\(mac: "Accessibility")") == "Accessibilit\u{E9}" && french("\(mac: "System Settings")").hasPrefix("R\u{E9}glages") && french("\(mac: "Don\u{2019}t Allow")") == "Ne pas autoriser" && Words.ofMac == "fr")
    check("English stays as it is there", ("\(mac: "Accessibility")" as Phrase).text == "Accessibility")
    MacNames.languages = ["en-US"]; check("an English Mac with French in the app", french("\(mac: "Accessibility")") == "Accessibility")
    MacNames.languages = ["de-DE"]; check("a German one", french("\(mac: "System Settings")").hasPrefix("System") && french("\(mac: "Accessibility")") == "Bedienungshilfen" && Words.ofMac == "en")
    for page in MacAccess.allCases.map(\.page) + ["Bypass System Protections", "Choose Apps", "Allow"] { MacNames.languages = ["fr-FR"]; check("macOS knows \(page)", MacNames.name(page) != page) }
    // A part that is only sometimes there is translated too
    check("parts of a sentence", french(Step(tool: "Bash", input: ["command": "ls && git push"]).title).contains("(et une autre)") && french(Step(tool: "Bash", input: ["command": "ls -a > ~/x; sudo ls; date"]).title).contains("(et 2 autres)")
        && french("\(Phrase(key: "Say it now"))\(true ? " and more" : "")") == "Dites-le maintenant et d\u{2019}autres")
    // A question must not end in an answer, or he hears it from himself
    Phrase.language = "fr"
    let question = Step.question(for: [Step(tool: "Bash", input: ["command": "git push && ls"]), Step(tool: "Write", input: ["file_path": "/tmp/a.txt"])]).text
    check("a question in French: \(question)", question.hasPrefix("Je voudrais lancer une commande git push (et une autre) et modifier a.txt.") && Words.french.meaning(of: String(question.split(separator: ".").last!)) == nil && Words.french.meaning(of: "Vous permettez") == nil)
}
