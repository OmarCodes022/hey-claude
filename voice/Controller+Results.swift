import Foundation

/// What came of the work, and who tells you.
extension Controller {
    func wrote(_ text: String) { (report, reportedAt) = (text, now) }

    func workEnded() {
        hidesWork = false
        permissions.workEnded()
        if noteAtWork { (noteAtWork, report) = (false, ""); return }  // Relay looks after that one
        if !report.isEmpty { finished.append(report) }
        if !finished.isEmpty { untold = finished.joined(separator: " "); job.done(at: reportedAt); flow.expectResult() }
        (report, finished) = ("", [])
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
        let isQuiet = state.talk == .listening && !microphone.isTalking && (hasCalledBack || now - reportedAt > (isLate ? 6 : 15) && -callSpokeAt.timeIntervalSinceNow > 6)
        guard state.talk == .off || isQuiet else { return }
        hasCalledBack = false
        (note, popup.hasMore) = (untold, true)
        Chime.play()
        if canTell { log("Claude did not tell it") } else { relay(untold, note: Relay.result(untold)) }
        job.drop()
        untold = ""
    }

    /// Whether Claude's own voice can tell you things. Then the Mac's voice stays out of it, even if he is late.
    var canTell: Bool { session.state.talk != .off && !isLate }

    // Claude's own voice first

    func relay(_ words: String, note: String) { laterRelays.append(Relay(words, note: note, at: now)) }

    func checkRelay(_ state: Session.State) {
        if relayed == nil, !laterRelays.isEmpty { relayed = laterRelays.removeFirst(); relayed!.wait(at: now) }
        guard let relay = relayed else { return }
        guard !microphone.isPaused else { return relayed!.wait(at: now) }
        if relay.isTold(startedTalking, talkedAt) { return (relayed, relaySpeech) = (nil, startedTalking) }
        let isTaken = state.talk == .speaking || flow.isOpen || microphone.isTalking || listener.isAsking || listener.isSpeaking || askedAt != nil
        if relay.isLate(at: now) || state.needsClick {  // a list on its screen would take the note for an answer
            guard !isTaken else { return }
            session.forget(relay.note)
            relayed = nil
            return macSays(relay.words)
        }
        if relay.sentAt != nil {
            if state.talk == .off { relayed!.lost() }
            return
        }
        guard !isTaken else { return relayed!.wait(at: now) }  // your turn, or another question, comes first
        guard state.isReady else { return }
        if state.talk == .off {
            if now - (callsForRelayAt ?? 0) > Flow.patience { callsForRelayAt = now; log("startCall to tell you something"); session.startCall() }  // again, if another app came in between
        } else if state.talk == .listening {
            (callsForRelayAt, isLate, noteAtWork) = (nil, false, !state.isWorking && !job.isOpen)
            log("asks Claude to say: \(relay.words)")
            relayed!.sent(at: now)
            session.note(relay.note)
        }
    }

    /// You do not want to hear it, or it is over.
    func dropRelay() {
        if let relayed { session.forget(relayed.note) }
        (relayed, callsForRelayAt) = (nil, nil)
    }

    /// Only for when Claude's own voice cannot.
    func macSays(_ text: String) {
        log("the Mac says: \(text)")
        listener.say(text)
    }
}
