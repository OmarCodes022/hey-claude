import Foundation

/// What came of the work, and who tells you.
extension Controller {
    func wrote(_ text: String) {
        guard stoppingSince == nil else { return }  // it was on its way when you stopped it
        guard !isAboutWish(text) else { return }
        if timerWish?.handedAt != nil {
            if Briefing.isNothing(text) { return timerWish!.isDone = true }
            if flow.isHushed { flow.unhush() }  // already now: the voice can say it before the work has ended. Not when you have called meanwhile
        }
        if tookBack { tookBack = false; flow.expectResult() }
        if now - askedWhatAt < 40, Briefing.isNothing(text) {  // a watch that goes on
            (askedWhatAt, noteAtWork, held) = (-.infinity, true, nil)
            sign.forget()
            job.drop()
            return act(flow.dismiss(at: now, for: 15))
        }
        (report, reportedAt) = (text, now)
    }

    func workEnded() {
        hidesWork = false
        permissions.workEnded()
        if noteAtWork, !endedInNote { (noteAtWork, report) = (false, ""); return }  // Relay looks after that one
        (noteAtWork, endedInNote) = (false, false)  // else his answer to the note has the result of something else in it
        if laterSince != nil, laterText == nil {
            (laterText, laterEndedAt) = ((finished + [report]).filter { !$0.isEmpty }.joined(separator: " "), now)
            (report, finished) = ("", [])
            return job.drop()
        }
        if !report.isEmpty { finished.append(report) }
        if !finished.isEmpty {
            untold = finished.joined(separator: " ")
            job.done(at: reportedAt)
            // He can begin to tell it before the work looks finished. You had dismissed him before that, so it is for you.
            if held != nil {}  // his next sentence may be the odd one
            else if flow.isSilentUntilCalled, startedTalking > max(reportedAt, dismissedAt) { flow.speakUp(); wasSilent = false } else { flow.expectResult() }
        }
        (report, finished) = ("", [])
    }

    /// The call tells you the result. But a call that started after the work did stays quiet about it, and there may be none.
    func checkUntold(_ state: Session.State) {
        // His last words can get here a moment after the work has ended. In a call he says them himself, but there is none now.
        if microphone.isShared, state.talk == .off, !wasBusy, !report.isEmpty, now - reportedAt > 0.3, now - stoppedAt > 5, laterSince == nil, held == nil { workEnded() }
        guard held == nil, !untold.isEmpty, !microphone.isPaused, state.talk != .speaking else { return }
        if Job.isTold(reportedAt, startedTalking, talkedAt) {
            // Told while it was still silent for something else, or in the same breath in which you dismissed him: at least show it.
            if cameFirst { relay(untold, note: Relay.result(untold)) } else if wasSilent && startedTalking > dismissedAt || startedTalking < min(reportedAt, dismissedAt) {
                (note, popup.more) = (untold, .show)
                Chime.play()
                log("its result was not heard")
            }
            if endedJobAt < reportedAt, laterSince == nil { comesBack() }  // told within another answer
            return untold = ""
        }
        if microphone.isShared {
            guard state.talk == .off else { return }
            relay(untold, note: Relay.result(untold))  // see showResult
            job.drop()
            return untold = ""
        }
        let isQuiet = state.talk == .listening && !microphone.isTalking && (hasCalledBack || now - reportedAt > (isLate ? 3 : 15) && -callSpokeAt.timeIntervalSinceNow > 6)
        guard state.talk == .off || isQuiet else { return }
        hasCalledBack = false
        (note, popup.more) = (untold, .show)
        Chime.play()
        if canTell { log("Claude did not tell it") } else { relay(untold, note: Relay.result(untold), isShown: true) }
        job.drop()
        untold = ""
    }

    /// Whether Claude's own voice can tell you things. Then the Mac's voice stays out of it, even if he is late.
    var canTell: Bool { session.state.talk != .off && !isLate }

    /// At night, or at a locked Mac, with nobody there and no talk for half an hour: then a result waits, and wakes nobody.
    nonisolated static func isAlone(isLocked: Bool, unused: Double, sinceCall: Double, hour: Int = Calendar.current.component(.hour, from: .now)) -> Bool {
        (isLocked || Chime.isNight(hour: hour, idle: unused)) && unused > 600 && sinceCall > 1_800
    }

    // Claude's own voice first

    func relay(_ words: String, note: String, isShown: Bool = false) {
        var new = Relay(words, note: note, at: now)
        new.isShown = isShown
        laterRelays.append(new)
    }

    /// Another app has the microphone, so nobody talks and nobody listens: what is done only shows, one after the other. He tells it afterwards, unless you have put it away.
    private func showResult() {
        guard note == nil, askedAt == nil else { return }
        let words: String
        if relayed!.isResult, !relayed!.isShown { (words, relayed!.isShown) = (relayed!.words, true) }
        else if let next = laterRelays.firstIndex(where: { $0.isResult && !$0.isShown }) { (words, laterRelays[next].isShown) = (laterRelays[next].words, true) }
        else { return }
        log("shows it, and tells it later")
        Chime.play()
        comesBack()
        let end = now + 20
        tell(said: words, more: .show, until: { [weak self] in self.map { $0.now > end && Controller.unused() < 5 } ?? true })  // like a timer
    }

    /// You have read it there, so nobody has to tell it. What else waits still comes.
    func putAway() -> Bool {
        guard microphone.isAway, popup.state == .note, let read = note else { return false }
        if relayed?.isShown == true, relayed?.words == read { dropRelay() }
        else if let at = laterRelays.firstIndex(where: { $0.isShown && $0.words == read }) { laterRelays.remove(at: at) }
        else { return false }
        note = nil
        if !job.isOpen { popup.dismiss() }
        return true
    }

    func checkRelay(_ state: Session.State) {
        if relayed == nil, !laterRelays.isEmpty { relayed = laterRelays.removeFirst(); relayed!.wait(at: now) }
        guard let relay = relayed else { return }
        guard !microphone.isAway else {
            if microphone.isShared { showResult() }
            return relayed!.wait(at: now)
        }
        if relay.isTold(startedTalking, talkedAt) {
            if cameFirst, startedTalking > calledAt { return relayed = Relay(relay.words, note: relay.note, at: now) }
            if relay.isResult { comesBack() }
            return (relayed, relaySpeech, toldRelay) = (nil, startedTalking, relay)
        }
        let isTaken = state.talk == .speaking || isYourTurn || now - (laterSince ?? -.infinity) < 20 || microphone.isTalking || listener.isAsking || listener.isSpeaking || askedAt != nil
        if relay.isLate(at: now) || state.needsClick {  // a list on its screen would take the note for an answer
            guard !isTaken else { return }
            session.forget(relay.note)
            relayed = nil
            return macSays(relay.words)
        }
        if relay.sentAt != nil {
            if state.talk == .off { relayed!.lost() }
            if relayed!.isHopeless {  // something keeps ending the call, so it is only shown
                log("not told, only shown")
                relayed = nil
                tell(said: relay.words, more: .show)
            }
            return
        }
        if relay.isResult, Self.isIn(heardLines.filter { $0.at > relay.madeAt - 3 }.map(\.text).joined(separator: " "), relay.words) { log("told already"); comesBack(); return relayed = nil }
        guard !isTaken else { return relayed!.wait(at: now) }  // your turn, or another question, comes first
        if relay.isResult, state.talk == .off, Self.isAlone(isLocked: isLocked, unused: Self.unused(), sinceCall: now - max(calledAt, jobAt)) {
            if !relay.isShown { relayed!.isShown = true; tell(said: relay.words, more: .show) }  // he says it as soon as somebody is there, or calls
            return relayed!.wait(at: now)
        }
        guard state.isReady else { return }
        if state.talk == .off {
            if now - (callsForRelayAt ?? 0) > Flow.patience { callsForRelayAt = now; log("startCall to tell you something"); session.startCall() }  // again, if another app came in between
        } else if state.talk == .listening {
            (callsForRelayAt, isLate, noteAtWork) = (nil, false, !state.isWorking && !job.isOpen)
            log("asks Claude to say: \(relay.words)")
            relayed!.sent(at: now)
            trim.expect(relay.words, at: now)
            if now - stopSaidAt > 6 { flow.speakUp() }  // what the voice of the call says to the word itself is a guess, and comes first
            session.note(relay.note)
        }
    }

    /// Your plan has nothing left. Whoever waits for something hears it, once and as a whole sentence. Gives back whether somebody did.
    func reachedLimit(_ words: Phrase) -> Bool {
        let isWaiting = job.isOpen || !behind.jobs.isEmpty || laterSince != nil, isNew = now - saidLimitAt > 8
        (report, finished) = ("", [])  // what it wrote so far is no result
        if isNew, isWaiting || now - calledAt < 45 { sayLimit(words) } else if isNew { log("the plan is used up, but nobody waits") }  // you hear it when you ask for something
        return isWaiting
    }

    /// Claude's own voice cannot say it, so this is what the Mac's voice is for.
    func sayLimit(_ words: Phrase) {
        saidLimitAt = now
        act(flow.close())
        session.hangUp()
        let end = now + 12
        tell(words, until: { [weak self] in self.map { $0.now > end } ?? true })
        macSays(words.text)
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
