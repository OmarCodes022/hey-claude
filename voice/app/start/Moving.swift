import AppKit

/// An app that runs from the window of its installer is not in the applications, so macOS does not find it for its permissions, and it is
/// gone once that window is closed. So it puts itself there.
@MainActor
enum Moving {
    private static let home = URL(fileURLWithPath: "/Applications/Hey Claude.app")
    /// Its name until 26 December 2026. Some things keep that name for good, because macOS and Claude Code know the app by them: the id
    /// `local.claude-voice`, the program `ClaudeVoice`, the settings folder, the certificate, and `CLAUDE_VOICE` in hooks.
    private static let old = URL(fileURLWithPath: "/Applications/Claude Voice.app")

    /// From an installer, or from the hidden place where macOS runs what was just downloaded.
    nonisolated static func isOnlyVisiting(_ path: String) -> Bool { path.hasPrefix("/Volumes/") || path.contains("/AppTranslocation/") }

    /// Whether it moved, and the one in the applications opens instead.
    static func toApplications() -> Bool {
        guard isOnlyVisiting(Bundle.main.bundlePath) else { return false }
        let files = FileManager.default
        do {
            let new = home.deletingLastPathComponent().appendingPathComponent(".Hey Claude \(UUID().uuidString).app")
            try files.copyItem(at: Bundle.main.bundleURL, to: new)
            close(home)
            if files.fileExists(atPath: home.path) { try files.trashItem(at: home, resultingItemURL: nil) }
            try files.moveItem(at: new, to: home)
        } catch {
            let alert = NSAlert()
            (alert.messageText, alert.informativeText) = (shown("Put Hey Claude into Applications"), shown("Drag it there in the window of the installer, and open it from there. It could not do that itself: \(error.localizedDescription)"))
            NSApp.activate()
            alert.runModal()
            return true
        }
        openAgain(home)
        return true
    }

    /// The app with the old name goes to the Trash, once. Both are the same app to macOS, so only one may be there. Gives back what you should know.
    static func replaceOld() -> Phrase? {
        guard Bundle.main.bundlePath == home.path, Bundle(url: old)?.bundleIdentifier == Bundle.main.bundleIdentifier else { return nil }
        let startsAtLogin = Login.isOn || HookServer.reply(["start_at_login"])?.contains("start_at_login = on") == true  // the old one knows it best, if it runs
        close(old)
        do { try FileManager.default.trashItem(at: old, resultingItemURL: nil) } catch {
            return "This app is called Hey Claude now. Please move the old Claude Voice in Applications to the Trash"
        }
        if startsAtLogin { Login.keep() }
        return nil
    }

    /// Ends the one that runs from there, and waits until it has let go of Claude and the microphone.
    private static func close(_ app: URL) {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "").filter { $0 != .current && $0.bundleURL?.path == app.path }
        running.forEach { $0.terminate() }
        let end = Date.now + 10
        while running.contains(where: { !$0.isTerminated }), .now < end { RunLoop.current.run(until: .now + 0.1) }
    }

    /// Once this one has ended, because only one can run.
    static func openAgain(_ app: URL = Bundle.main.bundleURL) {
        let shell = Process()
        shell.executableURL = URL(fileURLWithPath: "/bin/sh")
        shell.arguments = ["-c", "while kill -0 \(getpid()) 2>/dev/null; do sleep 0.1; done; exec /usr/bin/open \"$0\"", app.path]
        try? shell.run()
        NSApp.terminate(nil)
    }
}
