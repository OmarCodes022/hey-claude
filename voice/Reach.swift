import AppKit

/// Two things without which Claude does not get to where the work is: apps on another desktop, and your browser.
enum Reach {
    /// macOS goes to the desktop of an app when it is opened. It does unless somebody turned that off. Without it, Claude cannot get to
    /// an app while another one is in full screen.
    static var switchesDesktops: Bool {
        get {
            if let pretended { return pretended }
            CFPreferencesAppSynchronize(kCFPreferencesAnyApplication)
            return CFPreferencesCopyAppValue(key, kCFPreferencesAnyApplication) as? Bool ?? true
        }
        set {
            guard newValue != switchesDesktops else { return }
            guard pretended == nil else { return pretended = newValue }
            CFPreferencesSetValue(key, newValue as CFBoolean, kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
            CFPreferencesSynchronize(kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
            NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first?.terminate()  // it reads that when it starts, and macOS starts it again at once
        }
    }
    nonisolated(unsafe) static var pretended: Bool?  // in tests, so that they leave your Mac alone
    private static let key = "AppleSpacesSwitchOnActivate" as CFString

    // The browser. Claude Code reaches it through an extension of Anthropic, with the accounts you are signed in to there.

    static let extensionPage = URL(string: "https://chromewebstore.google.com/detail/claude/\(extensionID)")!
    private static let extensionID = "fcoeoabgfenejglbffodgkkbkcdhcgfn"
    private static let browsers = [("com.google.Chrome", "Google/Chrome"), ("company.thebrowser.Browser", "Arc/User Data"), ("com.brave.Browser", "BraveSoftware/Brave-Browser"),
                                   ("com.microsoft.edgemac", "Microsoft Edge"), ("com.vivaldi.Vivaldi", "Vivaldi")]

    /// The first one that is on this Mac.
    static var browser: URL? { browsers.lazy.compactMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0.0) }.first }

    /// What Claude Code has written down about it. Read again after some seconds, because the page looks each second.
    private static var known: [String: Any] {
        if -readAt.timeIntervalSinceNow > 4 {
            let file = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude.json")
            (noted, readAt) = ((try? JSONSerialization.jsonObject(with: Data(contentsOf: file))) as? [String: Any] ?? [:], .now)
        }
        return noted
    }
    nonisolated(unsafe) private static var noted: [String: Any] = [:], readAt = Date.distantPast
    /// You have already told Claude Code to always use it.
    static var isUsual: Bool { known["claudeInChromeDefaultEnabled"] as? Bool ?? false }

    /// Nothing when macOS does not let the app look there.
    static var hasExtension: Bool? {
        if known["cachedChromeExtensionInstalled"] as? Bool == true { return true }
        let support = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support"), files = FileManager.default
        var canLook = false
        for (_, folder) in browsers {
            guard let profiles = try? files.contentsOfDirectory(at: support.appendingPathComponent(folder), includingPropertiesForKeys: nil) else { continue }
            canLook = true
            if profiles.contains(where: { files.fileExists(atPath: $0.appendingPathComponent("Extensions/\(extensionID)").path) }) { return true }
        }
        return canLook ? false : nil
    }

    static func getExtension() {
        guard let browser else { return }
        NSWorkspace.shared.open([extensionPage], withApplicationAt: browser, configuration: NSWorkspace.OpenConfiguration())
    }
}
