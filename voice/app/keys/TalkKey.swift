/// The key for talking. A short press is the same as saying the name. While it is held, it is push to talk.
struct TalkKey {
    /// Seconds. Nobody says a word and lets go in less, and a slow finger is still a short press.
    static let long = 0.7
    static let slowest = 2.5  // between two repeats of a held key

    private(set) var isDown = false
    /// It keeps the ears open now.
    private(set) var isHolding = false
    /// Something else closed the ears since: it does nothing more until the next press.
    private(set) var isSpent = false
    private var since = 0.0, lastAt = 0.0, wasSeen = false

    /// Gives back whether it is a press of its own, and not a held key that repeats itself.
    mutating func press(at now: Double) -> Bool {
        defer { lastAt = now }
        if isDown, now - lastAt < Self.slowest { return false }
        self = TalkKey()
        (isDown, since) = (true, now)
        return true
    }

    func isLong(at now: Double) -> Bool { isDown && now - since >= Self.long }
    mutating func hold() { isHolding = true }
    mutating func spend() { (isHolding, isSpent) = (false, true) }
    mutating func release() { self = TalkKey() }

    /// macOS did not say that it was let go. isPressed: what the keyboard says. That only counts once it has said yes.
    mutating func isLost(isPressed: Bool) -> Bool {
        if isDown, isPressed { wasSeen = true }
        return isDown && wasSeen && !isPressed
    }
}
