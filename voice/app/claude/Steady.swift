/// The screen is often read while it is being drawn again, and then half of it is missing. So a call or work that seems to be
/// gone only counts as over when it stays away for a moment.
struct Steady {
    static let moment = 0.5  // seconds
    private var goneAt: Double?
    var isWaiting: Bool { goneAt != nil }

    /// isCalling: nobody hung up, and Claude Code still has the microphone. Then its line is only covered by something else, as
    /// while Claude uses the Mac, and the call goes on unseen.
    mutating func settle(_ new: Session.State, after old: Session.State, at now: Double, isCalling: Bool = false) -> Session.State {
        let hasNoCall = new.talk == .off && old.talk != .off, hasNoWork = !new.isWorking && old.isWorking, hasNoList = !new.needsClick && old.needsClick
        guard hasNoCall || hasNoWork || hasNoList else { goneAt = nil; return new }
        goneAt = goneAt ?? now
        guard now - goneAt! < Self.moment else {
            guard hasNoCall, isCalling, old.talk != .connecting else { goneAt = nil; return new }
            var hidden = new
            (hidden.talk, hidden.isMuted, hidden.isHidden) = (.listening, old.isMuted, true)
            return hidden
        }
        var kept = new
        if hasNoCall { (kept.talk, kept.isMuted) = (old.talk, old.isMuted) }
        if hasNoList { (kept.needsClick, kept.isReady) = (true, false) }
        if hasNoWork { (kept.isBusy, kept.hasAgents) = (old.isBusy, old.hasAgents) }
        return kept
    }
}
