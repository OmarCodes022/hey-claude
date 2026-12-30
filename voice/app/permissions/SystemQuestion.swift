import AppKit

/// A window in which macOS itself asks something, for example whether an app may see your contacts. Claude knows nothing of
/// it, and no app may answer it for you. So all this does is notice it, and say what it asks.
enum SystemQuestion {
    private static let askers: Set = ["com.apple.UserNotificationCenter", "com.apple.SecurityAgent", "com.apple.accessibility.universalAccessAuthWarn",
                                      "com.apple.coreservices.uiagent"]

    nonisolated(unsafe) static var pretended: Bool?  // in tests
    /// The window of your password app, which our own tool opens when Claude needs a login. Without that it is your own business.
    private static let logins = "com.apple.AutoFillPanelService"
    static let needsFinger: Phrase = "Your password app is open. Choose the login, and confirm it with your finger."
    static func isOpen(whileWorking: Bool = false) -> Bool {
        if let pretended { return pretended }
        return shows(askers) || whileWorking && shows([logins])
    }
    private static func shows(_ who: Set<String>) -> Bool {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return windows.contains { window in
            guard let pid = window[kCGWindowOwnerPID as String] as? pid_t, let bounds = window[kCGWindowBounds as String] as? [String: Any],
                  let height = bounds["Height"] as? Double, height > 60 else { return false }
            return NSRunningApplication(processIdentifier: pid)?.bundleIdentifier.map(who.contains) ?? false
        }
    }

    /// In words to say. macOS writes down what it asks, but only an administrator may read that.
    /// Nothing for a question about another app: whoever uses that sits in front of it.
    static func words() async -> Phrase? {
        if pretended == nil, !shows(askers), shows([logins]) { return needsFinger }
        let written = await Checks.shell(#"/usr/bin/log show --last 15s --style compact --predicate 'process == "tccd" AND (eventMessage CONTAINS "AUTHREQ_PROMPTING" OR eventMessage CONTAINS "Prompting for access to indirect object") OR process == "replayd" AND eventMessage CONTAINS "userAcknowledgementAlert" OR process == "tccd" AND eventMessage CONTAINS "AUTHREQ_SUBJECT"'"#, seconds: 5)
        let (what, app) = read(written)
        if what != nil, app != "Hey Claude" { return nil }
        let who = app.map { Phrase(said: $0) } ?? "an app", question: Phrase = what.map { "macOS asks if \(who) may \($0)." } ?? "macOS asks something."
        return hasVoiceControl ? "\(question) Say: click \(mac: "Allow"), or: click \(mac: "Don\u{2019}t Allow")." : "\(question) Only you can answer it, on the screen."
    }

    /// The newest question in it.
    static func read(_ written: String) -> (what: Phrase?, app: String?) {
        // The question about the screen comes from another part of macOS, which first looks up for whom.
        let lines = written.split(separator: "\n")
        if let at = lines.lastIndex(where: { $0.contains("userAcknowledgementAlert") }), let pid = lines[at].range(of: #"replayd\[\d+"#, options: .regularExpression).map({ lines[at][$0].dropFirst(8) }),
           let whom = lines[..<at].last(where: { $0.contains("AUTHREQ_SUBJECT: msgID=\(pid).") })?.components(separatedBy: "subject=").last?.prefix(while: { $0 != "," }) {
            return ("record the screen", String(whom) == "local.claude-voice" ? "Hey Claude" : String(whom))
        }
        let other = "Prompting for access to indirect object "  // one app that wants to control another
        guard let line = written.split(separator: "\n").last(where: { $0.contains("AUTHREQ_PROMPTING") || $0.contains(other) }) else { return (nil, nil) }
        if let at = line.range(of: other), let by = line.range(of: " by ", options: .backwards), at.upperBound < by.lowerBound {
            return ("control \(line[at.upperBound..<by.lowerBound])", line[by.upperBound...].trimmingCharacters(in: .whitespaces))
        }
        func after(_ mark: String, until end: Character) -> String? {
            line.range(of: mark).map { String(line[$0.upperBound...].prefix { $0 != end }) }
        }
        let service = after("service=kTCCService", until: ",") ?? "", id = after("Sub:{", until: "}") ?? ""
        let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id).map { $0.deletingPathExtension().lastPathComponent }
        return (known[service] ?? "do something new", id == Bundle.main.bundleIdentifier ? "Hey Claude" : id.contains("claude-code") ? "Claude Code" : app)
    }

    private static let known: [String: Phrase] = [
        "AddressBook": "see your contacts", "Calendar": "see your calendar", "Reminders": "see your reminders", "Photos": "see your photos",
        "MediaLibrary": "see your music", "Microphone": "use the microphone", "Camera": "use the camera", "SpeechRecognition": "use speech recognition",
        "AudioCapture": "listen to what other apps play", "ScreenCapture": "record the screen", "AppleEvents": "control another app",
        "Accessibility": "control this Mac", "SystemPolicyDesktopFolder": "see your desktop folder", "SystemPolicyDocumentsFolder": "see your documents folder",
        "SystemPolicyDownloadsFolder": "see your downloads folder", "SystemPolicyNetworkVolumes": "see files on the network",
        "SystemPolicyRemovableVolumes": "see files on an external drive", "SystemPolicyAppData": "see the data of other apps",
    ]

    /// Apple's own way to click by voice.
    private static var hasVoiceControl: Bool { UserDefaults(suiteName: "com.apple.Accessibility")?.bool(forKey: "CommandAndControlEnabled") ?? false }
}
