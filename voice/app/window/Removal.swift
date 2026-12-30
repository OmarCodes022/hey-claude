import AppKit
import ServiceManagement

/// Takes the app away again. Everything goes to the Trash, so a mistake can be undone.
@MainActor
enum Removal {
    static func run() {
        try? SMAppService.mainApp.unregister()
        Notifiers.set(quiet: false)
        Installer.tidy()
        NSWorkspace.shared.recycle(what()) { _, error in
            DispatchQueue.main.async {
                guard let error else { return NSApp.terminate(nil) }
                let alert = NSAlert()
                (alert.messageText, alert.informativeText) = (shown("Not everything could be removed"), error.localizedDescription)
                alert.runModal()
            }
        }
    }

    /// Not the folder in which Claude worked.
    static func what() -> [URL] { [Bundle.main.bundleURL, Settings.folder].filter { FileManager.default.fileExists(atPath: $0.path) } }
}
