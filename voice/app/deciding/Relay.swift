import Foundation

/// Something the app has to tell you, in Claude's own voice. That voice only knows what stands in the chat, so the app writes a
/// note there. The Mac's voice is the backup, for when nothing comes of it.
struct Relay {
    /// How each note begins, so that it is not taken for something you asked for.
    static let mark = "A note from the Hey Claude app"
    static let patience = 30.0  // seconds. Measured: it takes about nine, and longer when the call has to start first
    let words: String, note: String
    private var since: Double
    private(set) var sentAt: Double?, losses = 0

    init(_ words: String, note: String, at now: Double) { (self.words, self.note, since) = (words, note, now) }

    /// Tried with nine wordings in real calls. Without the example, and the reason at the end, the voice tells you that there is a
    /// message in your chat, or what "the agent" replied.
    static func say(_ words: String) -> String { ask("\(words) Tell me just that, in one short sentence", "Your Mac is asking if an app may use the camera. Only you can answer that, on the screen.") }
    /// The app only wants to hear those words again. Other notes give it something to do.
    static func isToSay(_ note: String) -> Bool { note.contains("Tell me just that") || note.contains("Write just that question") }
    static func question(_ words: String) -> String {
        "\(mark), which I did not type: I still have to answer this: \"\(words)\" Write just that question again, word for word, and end there. My answer goes to the app."
    }
    static func result(_ words: String) -> String {
        ask("You finished some work, and I have not heard how it went: \(words.prefix(900)) Tell me just that, in one or two short sentences", "Your photos are sorted. Three of them could not be opened.")
    }

    /// What the voice of the call kept for itself.
    static func timer(_ said: String) -> String {
        "\(mark), which I did not type: on the call I have just said: \"\(said.prefix(600))\" Each such note is a new wish, also with the same words. If I ask you there for a timer, an alarm or a reminder, to end one, or how long one still runs, "
            + "do that now with the timer command, and nothing else that I ask for there. Write in one short sentence what came of it, like: \"Your timer for five minutes is set, also when this call ends.\" "
            + "If I only talk about such a thing, do nothing and write only \"\(Briefing.nothingNew)\" Then go on with your work."
    }

    /// Said while the key was still held.
    static func again(_ words: String) -> String {
        ask("I was still talking when you said this, so I did not hear it: \"\(words.prefix(900))\" Tell me just that once more, in the same words", "Yes, I can hear you.")
    }

    private static func ask(_ what: String, _ example: String) -> String {
        "\(mark), which I did not type: \(what), and go on with your work. On the call, say it as yourself, and end there: "
            + "no word of an agent, a reply, a note or a chat, because I cannot see them. For example: \"\(example)\""
    }

    /// Its time only runs while it could be told.
    mutating func wait(at now: Double) { since = now }
    mutating func sent(at now: Double) { sentAt = now }
    /// The call ended before it was told, for example because a meeting took the microphone. A new one gets it again.
    /// Twice at most: whoever hears the same thing again and again stops listening.
    mutating func lost() { (sentAt, losses) = (nil, losses + 1) }
    var isHopeless: Bool { losses > 1 }
    /// The session answers the note first, and that takes longer than a second. Words before that are about something else.
    /// But when they go on and on, the note is in them.
    func isTold(_ talkStart: Double, _ talkEnd: Double) -> Bool { sentAt.map { talkStart > $0 + 1.5 || talkEnd > $0 + 4 } ?? false }
    func isLate(at now: Double) -> Bool { now - since > Self.patience }
}
