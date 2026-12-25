/// After a break of some minutes, Claude has to read the whole conversation again before it can begin. Measured: 19 seconds with
/// 200,000 tokens, and 2 to 4 after it was summed up. So a long one is summed up while nobody needs anything.
struct Tidy {
    static let command = "/compact Keep what the user likes and how they want things done, the ways that worked in their apps, names, and everything that is not finished."
    private static let limit = 100_000  // tokens
    private static let quiet = 60.0  // seconds in which nobody wanted anything. Not much later, because after 5 minutes it takes longer
    private static let patience = 300.0, again = 1_800.0

    var size = 0  // of the conversation, as Claude Code last wrote it down
    private(set) var isRunning = false
    private var quietSince: Double?, startedAt = -Double.infinity, hasBegun = false

    /// Call this often. Whether to begin now.
    mutating func isDue(isQuiet: Bool, at now: Double) -> Bool {
        guard isQuiet, !isRunning, size > Self.limit else { quietSince = nil; return false }
        quietSince = quietSince ?? now
        return now - quietSince! >= Self.quiet && now - startedAt > Self.again  // if it did not help, not again and again
    }

    mutating func begin(at now: Double) { (isRunning, startedAt, hasBegun, quietSince) = (true, now, false, nil) }

    /// Whether it has just ended. isBusy: what the screen of Claude Code says.
    mutating func hasEnded(isBusy: Bool, at now: Double) -> Bool {
        guard isRunning else { return false }
        if isBusy { hasBegun = true }
        guard hasBegun && !isBusy || now - startedAt > Self.patience else { return false }
        (isRunning, size) = (false, 0)
        return true
    }

    /// Somebody wants something, and that comes first. It is tried again later.
    mutating func stop() { (isRunning, startedAt) = (false, -.infinity) }
}
