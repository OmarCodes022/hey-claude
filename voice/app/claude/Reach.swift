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
    nonisolated(unsafe) static var pretendedExtension: Bool?
    nonisolated(unsafe) static var pretended: Bool?  // in tests, so that they leave your Mac alone
    private static let key = "AppleSpacesSwitchOnActivate" as CFString

    // The browser. Claude Code reaches it through an extension of Anthropic, with the accounts you are signed in to there.

    static let extensionPage = URL(string: "https://chromewebstore.google.com/detail/claude/\(extensionID)")!
    private static let extensionID = "fcoeoabgfenejglbffodgkkbkcdhcgfn"
    private static let browsers = [("com.google.Chrome", "Google/Chrome"), ("company.thebrowser.Browser", "Arc/User Data"), ("com.brave.Browser", "BraveSoftware/Brave-Browser"),
                                   ("com.microsoft.edgemac", "Microsoft Edge"), ("com.vivaldi.Vivaldi", "Vivaldi")]

    /// The one that opens their links. Nobody needs an extension in a browser that they do not use.
    static var usual: URL? { pretendedBrowser ?? NSWorkspace.shared.urlForApplication(toOpen: URL(string: "https://example.com")!) }
    nonisolated(unsafe) static var pretendedBrowser: URL?
    /// The usual one, if the extension exists for it. There is none for Safari and Firefox: Claude uses those like any other app.
    static var browser: URL? { usual.flatMap { url in Bundle(url: url)?.bundleIdentifier.flatMap { id in browsers.contains { $0.0 == id } ? url : nil } } }
    /// Any on this Mac that the extension exists for.
    static var anyBrowser: URL? { browser ?? browsers.lazy.compactMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0.0) }.first }
    /// The name of the usual one when there is no extension for it.
    static var plainBrowser: String? { browser == nil ? usual?.deletingPathExtension().lastPathComponent : nil }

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

    /// In any of them, because then Claude can use it. Nothing when macOS does not let the app look there.
    static var hasExtension: Bool? {
        if let pretendedExtension { return pretendedExtension }
        return known["cachedChromeExtensionInstalled"] as? Bool == true ? true : isExtension(in: browsers.map(\.1))
    }
    /// In the one they really use, where they are signed in.
    static var isInUsual: Bool? {
        if let pretendedExtension { return pretendedExtension }
        let id = browser.flatMap { Bundle(url: $0)?.bundleIdentifier }
        return isExtension(in: browsers.filter { $0.0 == id }.map(\.1))
    }
    private static func isExtension(in folders: [String]) -> Bool? {
        let support = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support"), files = FileManager.default
        var isHidden = false
        for folder in folders.map(support.appendingPathComponent) {
            guard let profiles = try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else {
                if files.fileExists(atPath: folder.path) { isHidden = true }  // else it was never opened, so it has none
                continue
            }
            if profiles.contains(where: { files.fileExists(atPath: $0.appendingPathComponent("Extensions/\(extensionID)").path) }) { return true }
        }
        return isHidden ? nil : false
    }

    static func getExtension() {
        guard let browser = anyBrowser else { return }
        NSWorkspace.shared.open([extensionPage], withApplicationAt: browser, configuration: NSWorkspace.OpenConfiguration())
    }
}
