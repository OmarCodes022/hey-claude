import Foundation

/// "Stop" and its like, said while he works. In the file of the talk they only stand when the step is over, but on his screen at once.
struct Early {
    private static let mark = "User (voice): ", bottom = 24
    private var seen: [String] = [], given: [(text: String, at: Double)] = []
    private var openAt = -Double.infinity
    /// Its line in the file can come much later: when the call has ended, only with the next one.
    private static let late = 900.0

    /// What is new on the screen and a command. Only while you could have said it just now: older lines can be drawn again.
    mutating func look(_ lines: [String], _ state: Session.State, at now: Double) -> [String] {
        if state.talk != .off, state.talk != .connecting, !state.isMuted { openAt = now }
        given.removeAll { now - $0.at > Self.late }
        let all = Self.said(lines), new = all.filter { text in !given.contains { $0.text == text && now - $0.at < 10 } && all.filter { $0 == text }.count > seen.filter { $0 == text }.count }
        seen = all
        guard state.isBusy, now - openAt < 5, let last = new.last, Command(last) != nil else { return [] }
        given.append((last, now))
        return [last]
    }

    /// Whether the app knows it already. Then its line in the file is the same one, and not a second.
    mutating func take(_ text: String) -> Bool {
        guard let at = given.firstIndex(where: { $0.text == text }) else { return false }
        given.remove(at: at)
        return true
    }

    static func said(_ lines: [String]) -> [String] {
        let end = lines.lastIndex { $0.contains { $0 != " " } } ?? 0
        return lines[max(0, end - bottom)..<min(lines.count, end + 1)].filter { $0.hasPrefix(mark) }.map { $0.dropFirst(mark.count).trimmingCharacters(in: .whitespaces) }
    }
}
