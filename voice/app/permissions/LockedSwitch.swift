import Foundation

/// Claude Code has a switch of its own for spoken requests while the Mac is locked, and only takes it from its own list. What the app
/// passes on does not count there (seen 26 December). It is a safety switch, so the app opens the list, and you turn it on.
enum LockedSwitch {
    static let name = "Voice requests while locked"

    /// What the list on Claude's screen says, or nothing while it is not there.
    static func read(_ lines: [String]) -> Bool? {
        guard let line = lines.first(where: { $0.contains(name) }) else { return nil }
        let end = line.trimmingCharacters(in: CharacterSet(charactersIn: " \u{2502}"))
        return end.hasSuffix(" on") ? true : end.hasSuffix(" off") ? false : nil
    }
    static func isListOpen(_ lines: [String]) -> Bool { lines.contains { $0.contains("Search settings") || $0.contains("esc to go back") || $0.contains("esc to clear") } || read(lines) != nil }
}

extension Session {
    /// Shows the list, with only this switch in it. Nothing is pressed twice, because a second Return would turn something over.
    func openLockedSwitch() {
        press("/config")
        after(0.8, startedAt) { session in
            guard session.lines.contains(where: { $0.hasPrefix("❯") && $0.contains("/config") }) else { return }
            session.press("\r")
            session.after(1.5, session.startedAt) { if LockedSwitch.isListOpen($0.lines) { $0.press("locked") } }
        }
    }
    func closeLockedSwitch(tries: Int = 5) {
        guard tries > 0, LockedSwitch.isListOpen(lines) else { return }
        press("\u{1B}")
        after(0.6, startedAt) { $0.closeLockedSwitch(tries: tries - 1) }
    }
}
