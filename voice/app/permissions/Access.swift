import AppKit

/// The two switches that decide how much Claude may do without you. Only you can turn them on: with a click, or with a spoken yes when Claude asks for one.
@MainActor
enum Access {
    static func switches(_ settings: Settings, changed: @escaping () -> Void) -> [MenuBar.Switch] {
        [.init(title: "Never ask for permission", isOn: { settings.hasFullAccess }, turn: {
            guard settings.hasFullAccess || agreesFull(settings) else { return }
            settings.hasFullAccess.toggle()
            changed()
        }), .init(title: "Work while the Mac is locked", isOn: { settings.whileLocked }, turn: {
            guard settings.whileLocked || agreesLocked() else { return }
            settings.whileLocked.toggle()
            changed()
        })]
    }

    static func agreesFull(_ settings: Settings) -> Bool {
        let yes = agrees("Give Claude full access?", """
            It will never ask before it changes or deletes files, runs commands, or sends something in your name. Whoever this \
            Mac hears can tell it to. Claude Code warns that this can be dangerous, that it is meant for a Mac that can easily be \
            restored, and that you take all responsibility. Your yes here is also the answer to that warning.
            """)
        if yes { settings.agreedAt = .now }
        return yes
    }

    static func agreesFresh() -> Bool { agrees("Start fresh?", "Claude forgets all of your earlier talks. Your settings and your voice stay.") }

    static func agreesLocked() -> Bool {
        agrees("Let Claude work while the Mac is locked?", """
            Anyone near your Mac can then give it work by voice, without your password. Apps still cannot be clicked while it is \
            locked, and nothing works while it sleeps.
            """)
    }

    static var answerInTests: Bool?
    private static func agrees(_ question: Phrase, _ details: Phrase) -> Bool {
        if let answerInTests { return answerInTests }  // nobody is there to click
        let alert = NSAlert()
        (alert.messageText, alert.informativeText) = (question.text, shown("\(details) Work that is running now ends."))
        alert.addButton(withTitle: shown("Turn On"))
        alert.addButton(withTitle: shown("Cancel"))
        NSApp.activate()
        return alert.runModal() == .alertFirstButtonReturn
    }
}
