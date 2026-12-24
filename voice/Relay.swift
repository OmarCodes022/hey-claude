import Foundation

/// Something the app has to tell you, in Claude's own voice. That voice only knows what stands in the chat, so the app writes a
/// note there. The Mac's voice is the backup, for when nothing comes of it.
struct Relay {
    /// How each note begins, so that it is not taken for something you asked for.
    static let mark = "A note from the Claude Voice app"
    static let patience = 30.0  // seconds. Measured: it takes about nine, and longer when the call has to start first
    let words: String, note: String
    private var since: Double
    private(set) var sentAt: Double?

    init(_ words: String, note: String, at now: Double) { (self.words, self.note, since) = (words, note, now) }

    /// Tried with nine wordings in real calls. Without the example, and the reason at the end, the voice tells you that there is a
    /// message in your chat, or what "the agent" replied.
    static func say(_ words: String) -> String { ask("\(words) Tell me just that, in one short sentence", "Your Mac is asking if an app may use the camera. Only you can answer that, on the screen.") }
    static func result(_ words: String) -> String {
        ask("You finished some work, and I have not heard how it went: \(words.prefix(900)) Tell me just that, in one or two short sentences", "Your photos are sorted. Three of them could not be opened.")
    }

    private static func ask(_ what: String, _ example: String) -> String {
        "\(mark), which I did not type: \(what), and go on with your work. On the call, say it as yourself, and end there: "
            + "no word of an agent, a reply, a note or a chat, because I cannot see them. For example: \"\(example)\""
    }

    /// Its time only runs while it could be told.
    mutating func wait(at now: Double) { since = now }
    mutating func sent(at now: Double) { sentAt = now }
    /// The call ended before it was told, for example because a meeting took the microphone. A new one gets it again.
    mutating func lost() { sentAt = nil }
    /// The session answers the note first, and that takes longer than a second. Words before that are about something else.
    /// But when they go on and on, the note is in them.
    func isTold(_ talkStart: Double, _ talkEnd: Double) -> Bool { sentAt.map { talkStart > $0 + 1.5 || talkEnd > $0 + 4 } ?? false }
    func isLate(at now: Double) -> Bool { now - since > Self.patience }
}
