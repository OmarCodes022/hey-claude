import Foundation

/// Plain settings in one small file, in ~/Library/Application Support/Claude Voice. The folder keeps the old name of the app, so that an update finds them.
final class Settings {
    static let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Claude Voice")
    private static let file = folder.appendingPathComponent("settings.json")

    /// The screen follows the language at once. Somebody new begins in the one of their Mac.
    private var values: [String: Any] = [:] { didSet { followLanguage() } }
    private func followLanguage() { Phrase.language = text("language") ?? (isSetUp ? "en" : Words.ofMac) }
    private var readAt: Date?
    /// Somebody wrote a mistake into the file. A copy of it is kept before anything is saved.
    private(set) var isBroken = false { didSet { if isBroken { news = "There was a mistake in the settings file. A copy of it is in settings-broken.json" } } }
    var news: Phrase?  // for whoever can tell it
    private(set) var isSaved = true

    init() {
        try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        if !reload() { followLanguage() }  // there is no file yet
    }

    /// Reads the file again if somebody changed it. A file with a mistake in it changes nothing.
    func reload() -> Bool {
        let date = (try? FileManager.default.attributesOfItem(atPath: Self.file.path))?[.modificationDate] as? Date
        guard date != readAt else { return false }
        readAt = date
        guard let new = (try? JSONSerialization.jsonObject(with: Data(contentsOf: Self.file))) as? [String: Any] else {
            isBroken = date != nil
            return false
        }
        (values, isBroken) = (new, false)
        return true
    }

    /// Where Claude works. Claude Code has to trust this folder.
    var folder: String { (text("folder") ?? "~" as String).replacingOccurrences(of: "~", with: NSHomeDirectory(), options: .anchored) }
    var isWithoutFolder: Bool { text("folder") == nil }
    /// A new folder that this app has made for Claude, with nothing in it. Then its question whether you trust it needs no answer of yours: what it warns
    /// of are files in there. Anything else in it, or another folder, and it is up to you.
    func isOwnEmptyFolder(_ path: String) -> Bool {
        let real = { (path: String) in URL(fileURLWithPath: path).resolvingSymlinksInPath().path }
        var above = URL(fileURLWithPath: folder)
        while above.path != "/" {  // servers of a folder above count in it too
            if FileManager.default.fileExists(atPath: above.appendingPathComponent(".mcp.json").path) { return false }
            above.deleteLastPathComponent()
        }
        return text("made_folder") == folder && real(path) == real(folder) && Self.isEmpty(folder)
    }
    static func isEmpty(_ path: String) -> Bool { (try? FileManager.default.contentsOfDirectory(atPath: path))?.allSatisfy { $0 == ".DS_Store" } ?? false }
    var claude: String { text("claude") ?? "claude" }
    var model: String { text("model") ?? "sonnet" }
    /// How long it thinks. Quick answers matter most here, and background agents do the hard work.
    var effort: String { text("effort").flatMap { ["low", "medium", "high"].contains($0) ? $0 : nil } ?? "low" }
    /// How much Claude asks: nothing for somebody new, "auto" lets it judge by itself, "manual" asks for every change.
    /// Who used the app before that was so keeps "auto": an update must not give Claude more access.
    var permissions: String {
        let text = text("permissions") ?? (isSetUp ? "auto" : "never")
        return text == "never" ? Self.never : ["auto", "manual", Self.never].contains(text) ? text : "auto"  // Claude Code would not start with another word
    }
    /// Claude never asks. Claude Code wants you to accept that once on its screen.
    var hasFullAccess: Bool {
        get { permissions == Self.never }
        set {
            guard newValue != hasFullAccess else { return }
            if newValue { save("permissions_before", permissions) }
            save("permissions", newValue ? Self.never : text("permissions_before") ?? "auto")  // back to what it was, and not to less
        }
    }
    private static let never = "bypassPermissions"
    /// You said yes to it, and were told what Claude Code warns of. So that yes is also the answer to its warning, once. The warning only
    /// comes when Claude starts again, and that waits until your talk is over.
    /// Kept in the file, because macOS opens the app again for some permissions.
    var agreedAt: Date {
        get { number("agreed_at").map { Date(timeIntervalSince1970: $0) } ?? .distantPast }
        set { set("agreed_at", newValue == .distantPast ? nil : newValue.timeIntervalSince1970) }
    }
    var hasJustAgreed: Bool { -agreedAt.timeIntervalSinceNow < 3_600 }
    /// Claude also takes spoken requests while the Mac is locked.
    var whileLocked: Bool {
        get { values["while_locked"] as? Bool ?? true }
        set { save("while_locked", newValue) }
    }
    /// What Claude Code's own switch for that said when the app last saw it.
    var isLockedAllowed: Bool {
        get { values["locked_allowed"] as? Bool ?? false }
        set { if newValue != isLockedAllowed { save("locked_allowed", newValue) } }
    }
    var pausedUntil: Date? {
        get { (values["paused_until"] as? Double).map(Date.init(timeIntervalSince1970:)).flatMap { $0 > .now && $0 < .now + 2 * Pause.day ? $0 : nil } }
        set { save("paused_until", newValue?.timeIntervalSince1970) }
    }
    /// "claude" or "hey-claude"
    var wake: String { text("wake") == "hey-claude" && knowsLongName ? "hey-claude" : "claude" }
    /// How easily its name wakes it, from 0 to 1.
    var easily: Double { part("wakes_easily") ?? 0.5 }
    /// How loud the sound is, from 0 to 1.
    var sound: Double { part("sound") ?? 1 }
    /// For yes, no, dismiss, stop and the live words. "en" or "fr".
    var language: String { text("language") ?? "en" }
    var hasLanguage: Bool { text("language") != nil }
    /// Apps you have allowed before. The next time one of them is needed, it asks for all of them at once, so that one yes lasts for the day.
    var apps: [String] { (values["apps"] as? [Any] ?? []).compactMap { $0 as? String } }
    func allowed(_ names: [String]) { set("apps", Array((names + apps.filter { !names.contains($0) }).prefix(12))) }
    /// Where the small sign for long work was dragged to, in the words of `Edge`.
    var signPlace: String? { text("sign_place") }
    var isPopupAtTop: Bool { flag("popup_at_top") ?? false }
    /// The name of a screen. Without it, the one with the mouse.
    var popupScreen: String? { text("popup_screen").flatMap { $0 == "mouse" ? nil : $0 } }
    var hasLiveWords: Bool { flag("live_words") ?? true }
    /// Hooks of others that ping when Claude Code is done stay quiet in this app.
    var quietsOthers: Bool { flag("quiet_others") ?? true }
    /// Claude may use your browser, with the accounts you are signed in to there.
    var usesBrowser: Bool { flag("browser") ?? Reach.isUsual }
    var tellsUpdates: Bool { flag("tells_updates") ?? true }
    /// The day of the last look at the small file on GitHub, see Updates. Only the date.
    var fileFetchedOn: String? {
        get { text("update_file_day") }
        set { save("update_file_day", newValue) }
    }
    /// Whether the hidden session also shows in the Claude app.
    var showsSession: Bool { flag("show_in_app") ?? isShownByScript }
    /// Before there was a switch for it, a small script did that. It goes on until the switch is used.
    var isShownByScript: Bool { claude.hasSuffix("claude-shown.sh") }
    /// Somebody has used it before, so the setup need not come up by itself.
    var isSetUp: Bool { flag("set_up") ?? (session != nil || isBroken) }
    /// Simple wishes are done by the Mac itself, once you have turned it on: it is new. Not for somebody who wants to be asked before every change.
    var actsItself: Bool { permissions != "manual" && flag("acts_itself") ?? false }
    /// The version that ran here last, and what somebody was already asked for.
    var lastVersion: String? { text("last_version") }
    /// Of an update: the version you do not want, and when to tell you again.
    var skippedVersion: String? { text("skipped_version") }
    var offersAgainAt: Double? { number("offers_again_at") }
    var askedNeeds: [String] { (values["asked_needs"] as? [Any] ?? []).compactMap { $0 as? String } }
    /// Where the setup was, for when macOS opens the app again in the middle of it.
    var setupStep: Int { isSetUp ? 0 : Int(number("setup_step") ?? 0) }
    /// Seconds it listens after its name, and after it said something. 0: always say the name.
    var listenSeconds: Double { number("listen_seconds").map { min(60, max(0, $0)) } ?? Flow.usual }
    /// For "talk", "dismiss" and "stop", like "option+c", or "off".
    var shortcuts: [String: String] { (values["shortcuts"] as? [String: Any] ?? [:]).compactMapValues { $0 as? String } }
    /// It only listens while you hold the key for talking.
    var isPushToTalk: Bool { talkMode == "push_to_talk" }
    var talkMode: String { text("talk_mode") == "push_to_talk" ? "push_to_talk" : "hands_free" }
    /// As it is shown. Without one that works, it is the usual one.
    var talkKey: Phrase { (Shortcut(shortcuts["talk"] ?? "") ?? Shortcut(HotKeys.Key.talk.usual))?.name ?? "" }
    var howToCall: Phrase { isPushToTalk ? "Hold \(talkKey)" : !FileManager.default.fileExists(atPath: wakeSound.path) ? "Press \(talkKey)" : "Say \u{201C}\(call)\u{201D}" }
    /// What you say to call it.
    var call: String { isLongName ? "Hey Claude" : "Claude" }
    var isLongName: Bool { wake != "claude" }
    /// Trained on a voice, so it stays outside the app. Both names end the same, so they share it.
    var wakeSound: URL { Self.folder.appendingPathComponent("claude.bin") }

    /// The checker, once it learned this voice.
    var wakeChecker: URL { Self.folder.appendingPathComponent("\(wake)-checker.bin") }

    /// The longer name is learned apart, and the checker does all of it: without its "Hey" there would be no difference.
    var knowsLongName: Bool { FileManager.default.fileExists(atPath: Self.folder.appendingPathComponent("hey-claude-checker.bin").path) }
    var learnedOn: Date? { number("learned").map { Date(timeIntervalSince1970: $0) } }
    func keep(longName checker: Data) -> Bool { (try? checker.write(to: Self.folder.appendingPathComponent("hey-claude-checker.bin"), options: .atomic)) != nil }
    /// The first one stays next to it as "claude-before.bin", because it can be better.
    func keep(voice: Data, checker: Data) -> Bool {
        let file = Self.folder.appendingPathComponent("claude.bin"), old = Self.folder.appendingPathComponent("claude-before.bin")
        if learnedOn == nil { try? FileManager.default.copyItem(at: file, to: old) }
        let before = try? Data(contentsOf: file)
        guard (try? voice.write(to: file, options: .atomic)) != nil else { return false }
        guard (try? checker.write(to: Self.folder.appendingPathComponent("claude-checker.bin"), options: .atomic)) != nil else {  // both or none
            if let before { try? before.write(to: file, options: .atomic) } else { try? FileManager.default.removeItem(at: file) }
            return false
        }
        save("learned", Date.now.timeIntervalSince1970.rounded())
        return true
    }

    /// The conversation that goes on after a restart.
    var session: String? {
        get { text("session") }
        set { save("session", newValue) }
    }

    func set(_ key: String, _ value: Any?) {
        if key == "permissions", value as? String == Self.never, !hasFullAccess { save("permissions_before", permissions) }  // for the way back
        save(key, value)
    }

    private func save(_ key: String, _ value: Any?) {
        _ = reload()  // so that nothing you changed is lost
        if isBroken {
            let copy = Self.folder.appendingPathComponent("settings-broken.json")
            try? FileManager.default.removeItem(at: copy)
            try? FileManager.default.copyItem(at: Self.file, to: copy)
            isBroken = false
        }
        values[key] = value
        let data = try? JSONSerialization.data(withJSONObject: values, options: [.prettyPrinted, .sortedKeys])
        isSaved = data.map { (try? $0.write(to: Self.file, options: .atomic)) != nil } ?? false
        if !isSaved { news = "The settings cannot be saved. Is \(Self.folder.path) locked?" }
    }

    private func number(_ key: String) -> Double? { (values[key] as? NSNumber)?.doubleValue }
    /// From 0 to 1, whatever somebody wrote there.
    private func part(_ key: String) -> Double? { number(key).map { min(1, max(0, $0)) } }
    private func text(_ key: String) -> String? { values[key] as? String }
    private func flag(_ key: String) -> Bool? { values[key] as? Bool }
    /// Without the paths and the conversation, for a report.
    var harmless: [String: Any] { values.filter { !["claude", "folder", "made_folder", "session", "popup_screen", "sign_place"].contains($0.key) } }
}
