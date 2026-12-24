import AppKit

/// The two switches that decide how much Claude may do without you. Only you can turn them on: with a click, or with a spoken yes when Claude asks for one.
@MainActor
enum Access {
    static func switches(_ settings: Settings, changed: @escaping () -> Void) -> [MenuBar.Switch] {
        [.init(title: "Full access, never ask", isOn: { settings.hasFullAccess }, turn: {
            guard settings.hasFullAccess || agreesFull() else { return }
            settings.hasFullAccess.toggle()
            changed()
        }), .init(title: "Work while the Mac is locked", isOn: { settings.whileLocked }, turn: {
            guard settings.whileLocked || agreesLocked() else { return }
            settings.whileLocked.toggle()
            changed()
        })]
    }

    static func agreesFull() -> Bool {
        agrees("Give Claude full access?", """
            It will never ask before it changes or deletes files, runs commands, or sends something in your name. Whoever this \
            Mac hears can tell it to. Claude Code asks you to accept this once, on its own screen.
            """)
    }

    static func agreesLocked() -> Bool {
        agrees("Let Claude work while the Mac is locked?", """
            Anyone near your Mac can then give it work by voice, without your password. Apps still cannot be clicked while it is \
            locked, and nothing works while it sleeps.
            """)
    }

    private static func agrees(_ question: String, _ details: String) -> Bool {
        let alert = NSAlert()
        (alert.messageText, alert.informativeText) = (question, details + " Work that is running now ends.")
        alert.addButton(withTitle: "Turn On")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate()
        return alert.runModal() == .alertFirstButtonReturn
    }
}
