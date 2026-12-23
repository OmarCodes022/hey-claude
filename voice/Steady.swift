/// The screen is often read while it is being drawn again, and then half of it is missing. So a call or work that seems to be
/// gone only counts as over when it stays away for a moment.
struct Steady {
    static let moment = 0.5  // seconds
    private var goneAt: Double?
    var isWaiting: Bool { goneAt != nil }

    mutating func settle(_ new: Session.State, after old: Session.State, at now: Double) -> Session.State {
        let hasNoCall = new.talk == .off && old.talk != .off, hasNoWork = !new.isWorking && old.isWorking
        guard hasNoCall || hasNoWork else { goneAt = nil; return new }
        goneAt = goneAt ?? now
        guard now - goneAt! < Self.moment else { goneAt = nil; return new }
        var kept = new
        if hasNoCall { (kept.talk, kept.isMuted) = (old.talk, old.isMuted) }
        if hasNoWork { (kept.isBusy, kept.hasAgents) = (old.isBusy, old.hasAgents) }
        return kept
    }
}
