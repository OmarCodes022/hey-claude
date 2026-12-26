/// What you asked for and still wait for: from the moment the session gets it until Claude tells you the result. While it
/// lasts there is one calm screen, and only its name opens the ears.
struct Job {
    private var startedAt: Double?
    private var doneAt: Double?

    /// The result is not told yet.
    private(set) var isOpen = false

    mutating func start(at now: Double) { (startedAt, doneAt, isOpen) = (now, nil, true) }

    /// The session has written its result. at: when it did.
    mutating func done(at time: Double) { if isOpen { doneAt = time } }

    mutating func drop() { (startedAt, doneAt, isOpen) = (nil, nil, false) }

    /// Call this often. talkStart and talkEnd: when Claude last began to talk, and was last heard.
    mutating func update(isWorking: Bool, talkStart: Double, talkEnd: Double, at now: Double) {
        guard isOpen, let startedAt else { return }
        if let doneAt { isOpen = !Self.isTold(doneAt, talkStart, talkEnd) }
        else if !isWorking, now - startedAt > 3 { drop() }  // it ended without a word
    }

    /// It began to talk after the result was there, or went on talking for longer than it takes to end a sentence.
    static func isTold(_ doneAt: Double, _ talkStart: Double, _ talkEnd: Double) -> Bool { talkStart > doneAt || talkEnd > doneAt + 1.5 }

    /// Only "I'll take care of that". You hear it, and that is enough.
    func isOnlyStart(_ talkStart: Double, at now: Double) -> Bool {
        guard isOpen, doneAt == nil, let startedAt else { return false }
        return talkStart < startedAt + 4 && now - talkStart < 4
    }
}
