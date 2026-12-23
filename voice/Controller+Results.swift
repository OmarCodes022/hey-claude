import Foundation

/// What came of the work, and who tells you.
extension Controller {
    func wrote(_ text: String) { (report, reportedAt) = (text, now) }

    func workEnded() {
        hidesWork = false
        permissions.workEnded()
        if !report.isEmpty { untold = report; job.done(at: reportedAt); flow.expectResult() }
        report = ""
    }

    /// The call tells you the result. But a call that started after the work did stays quiet about it, and there may be none.
    func checkUntold(_ state: Session.State) {
        guard !untold.isEmpty, !microphone.isPaused, state.talk != .speaking else { return }
        if Job.isTold(reportedAt, startedTalking, talkedAt) {
            if wasSilent, startedTalking > dismissedAt {  // told while it was still silent for something else, so at least show it
                (note, popup.hasMore) = (untold, true)
                Chime.play()
                log("its result was not heard")
            }
            return untold = ""
        }
        let isQuiet = state.talk == .listening && !microphone.isTalking && now - reportedAt > (isLate ? 6 : 15) && -callSpokeAt.timeIntervalSinceNow > 6
        guard state.talk == .off || isQuiet else { return }
        (note, popup.hasMore) = (untold, true)
        if canTell { log("Claude did not tell it"); Chime.play() } else { macSays(untold) }
        job.drop()
        untold = ""
    }

    /// Whether Claude's own voice can tell you things. Then the Mac's voice stays out of it, even if he is late.
    var canTell: Bool { session.state.talk != .off && !isLate }

    /// Only for when Claude's own voice cannot.
    func macSays(_ text: String) {
        log("the Mac says: \(text)")
        listener.say(text)
    }
}
