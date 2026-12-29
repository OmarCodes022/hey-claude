import Foundation

/// What you do: its name, a click, a key, or a spoken word.
extension Controller {
    func called() {
        guard hasBegun else { return appWindow.showSetup(at: appWindow.model.step) }
        if let pausedUntil { return tell("Paused until \(Pause.text(pausedUntil))", until: { [weak self] in self?.pausedUntil == nil }) }
        guard !microphone.isPaused else { return tell("Another app is using the microphone", until: { [weak self] in self?.microphone.isPaused != true }) }
        if let deafness, !flow.isPush { return tell(deafness) }  // the call has the microphone too, and may well hear you
        note = nil
        if askedAt != nil {  // first the question that is waiting
            return nameInQuestion()
        }
        if session.state.needsClick, session.state.talk == .off {  // you closed its window, and the question is still there
            Chime.play()
            return window.showQuestion()
        }
        guard !isShutOut else { return tell("Unlock your Mac first", until: { [weak self] in self?.isShutOut != true }) }
        guard session.state.isReady || session.state.talk != .off else {
            session.retry()
            callsAgainUntil = now + 20  // it comes as soon as it can
            if session.problem == nil, session.isSlow { return tell("Claude does not get ready. Its screen shows why", more: .show, until: { [weak self] in self?.session.state.isReady != false }) }
            return tell(session.problem ?? "Claude is starting", until: { [weak self] in self?.session.state.isReady != false })
        }
        listener.stop()
        (calledAt, hidesWork, stopsUntil) = (now, false, 0)
        act(flow.update(talk, isBusy: session.state.isWorking, isVoice: false, hasJob: job.isOpen, at: now) + flow.called(at: now))
    }

    /// It heard words, and the call wrote none. Only after its name or the key: otherwise it may have been talk with somebody else.
    func gotLost(_ words: String) {
        log("not written by the call: \(words)")
        guard now - calledAt < 45, askedAt == nil, !job.isOpen, !flow.isOpen, session.state.talk == .listening else { return }
        let end = now + 5
        tell("I did not get that. \(settings.howToCall) and try again", until: { [weak self] in self.map { $0.now > end || $0.flow.isOpen } ?? true })
    }

    /// The call as you would notice it: on a speaker that plays late, it is still talking a moment longer.
    var talk: Flow.Talk {
        let talk = session.state.talk
        return talk == .listening && isSpeakerLate && -callSpokeAt.timeIntervalSinceNow < 1 ? .speaking : talk
    }

    /// Its own voice can sound like the name for a moment, before the app knows what is being played.
    func nameHeard() {
        if flow.isPush || flow.isByHand { return }
        // Asked only now, since it takes some milliseconds. While Claude talks, its name always interrupts.
        if session.state.talk != .speaking, hasNewSound() { return log("like its name, but a sound had just begun") }
        log("name heard")
        if session.state.talk == .speaking, !flow.isSilent, -quietAt.timeIntervalSinceNow < 2 { return }
        if askedAt != nil { return nameInQuestion() }  // yes and no need no name, anything else does
        called()
    }

    func press(_ button: Popup.Button) {
        log("pressed \(button.rawValue)")
        switch button {
        case .dismiss: dismiss()
        case .stop: stopEverything()
        case .yes, .no: listener.stop(); permissions.answer(button == .yes)
        case .show: note = nil; window.show()
        case .signIn: signIn()
        case .open: openLacking()
        case .update: note = nil; startUpdate(shows: true)
        case .later: answerOffer(.later)
        case .skip: answerOffer(.skip)
        }
    }

    /// Leave me alone: ends the talking, the listening or the message, until you call again. Work goes on, and its result is still said.
    func dismiss() {
        endRing()
        if popup.state == .note, job.isOpen, session.state.talk != .speaking { return note = nil }  // only the note, the work is still there
        if let offer, note == offer.text { answerOffer(.later) }
        note = nil
        if popup.state == .working || job.isOpen { hidesWork = true }
        if [.connecting, .off].contains(session.state.talk) { session.hangUp() }
        callsAgainUntil = 0
        let isTelling = listener.isSpeaking && !listener.isAsking || relayed != nil
        if isTelling { listener.stop(); dropRelay() }
        // Whatever it still says about what came before. But not to hear a result would be as if the work had stopped.
        act(flow.dismiss(at: now, for: untold.isEmpty ? Flow.untilCalled : 0))
        (dismissedAt, sent, awaitsSince) = (now, nil, nil)
        popup.dismiss()
    }

    /// Ends the work, the talking and the questions.
    func stopEverything() {
        endRing()
        timerWish = nil
        listener.stop()
        stopsUntil = session.state.isWorking ? 0 : now + 10
        (sent, awaitsSince) = (nil, nil)
        (note, report, untold, finished, callsAgainUntil) = (nil, "", "", [], 0)
        if [.connecting, .off].contains(session.state.talk) { session.hangUp() }
        dropRelay()
        (noteAtWork, laterRelays, waitsForYou, waitedAt) = (false, [], false, -.infinity)
        job.drop()
        if !permissions.waiting.isEmpty { permissions.refuseAll() }
        if session.state.isWorking { stoppingSince = now }
        session.stopWork()
        act(flow.dismiss(at: now, for: 8))
    }

    /// Claude is gone, because of a new setting or by itself. What it was doing did not get done, so nothing it wrote is a result.
    func wasCut() {
        let hadJob = job.isOpen || session.state.isWorking && !noteAtWork
        timerWish?.again(at: now)
        if flow.isOpen { callsAgainUntil = now + 20 }
        (report, finished, noteAtWork, stoppingSince, waitsForYou, waitedAt) = ("", [], false, nil, false, -.infinity)
        job.drop()
        sent = nil
        if !permissions.waiting.isEmpty { permissions.refuseAll() }
        act(flow.close())
        guard hadJob else { return }
        let words = "I had to start again, so what I was working on did not get done."
        tell(words)
        if !restartsForYou { relay(words, note: Relay.say(words)) }
        restartsForYou = false
    }

    /// Until it has really stopped. A key press can get lost, so it tries again.
    func checkStopping(_ state: Session.State) {
        guard let since = stoppingSince else { return }
        if !state.isWorking { stoppingSince = nil; stoppedUntil = now + 1; log("stopped") }
        else if now - since > 10 { stoppingSince = nil; tell("It did not stop. Show its screen to end it there", more: .show) }
        else if now - stoppedAt > 2.5 { stoppedAt = now; if now - since > 2 { session.stopWork() } }
    }
}
