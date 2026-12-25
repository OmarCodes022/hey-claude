import Foundation

/// What you do: its name, a click, a key, or a spoken word.
extension Controller {
    func called() {
        guard hasBegun else { return appWindow.showSetup(at: appWindow.model.step) }
        if let pausedUntil { return tell("Paused until \(Pause.text(pausedUntil))", until: { [weak self] in self?.pausedUntil == nil }) }
        guard !microphone.isPaused else { return tell("Another app is using the microphone", until: { [weak self] in self?.microphone.isPaused != true }) }
        if let deafness { return tell(deafness) }
        note = nil
        if askedAt != nil {  // first the question that is waiting
            Chime.play()
            return hasSpoken = true
        }
        if session.state.needsClick, session.state.talk == .off {  // you closed its window, and the question is still there
            Chime.play()
            return window.showQuestion()
        }
        guard session.state.isReady || session.state.talk != .off else {
            session.retry()
            callsAgainUntil = now + 20  // it comes as soon as it can
            return tell("Claude is starting", until: { [weak self] in self?.session.state.isReady != false })
        }
        listener.stop()
        calledAt = now
        act(flow.update(talk, isBusy: session.state.isWorking, isVoice: false, hasJob: job.isOpen, at: now) + flow.called(at: now))
    }

    /// The call as you would notice it: on a speaker that plays late, it is still talking a moment longer.
    var talk: Flow.Talk {
        let talk = session.state.talk
        return talk == .listening && isSpeakerLate && -callSpokeAt.timeIntervalSinceNow < 1 ? .speaking : talk
    }

    /// Its own voice can sound like the name for a moment, before the app knows what is being played.
    func nameHeard() {
        if flow.isPush || flow.isByHand { return }
        log("name heard")
        if session.state.talk == .speaking, !flow.isSilent, -quietAt.timeIntervalSinceNow < 2 { return }
        if listener.isAsking { return }  // it waits for a yes or no now
        called()
    }

    func press(_ button: Popup.Button) {
        log("pressed \(button.rawValue)")
        switch button {
        case .dismiss: dismiss()
        case .stop: stopEverything()
        case .yes, .no: listener.stop(); permissions.answer(button == .yes)
        case .show: note = nil; window.show()
        }
    }

    /// Leave me alone: ends the talking, the listening or the message. Work goes on, and its result is still said.
    func dismiss(spoken: Bool = false) {
        note = nil
        if popup.state == .working || job.isOpen { hidesWork = true }
        if [.connecting, .off].contains(session.state.talk) { session.hangUp() }
        callsAgainUntil = 0
        let isTelling = listener.isSpeaking && !listener.isAsking || relayed != nil
        if isTelling { listener.stop(); dropRelay() }
        // It may still say something about what came before. But not to hear a result would be as if the work had stopped.
        act(flow.dismiss(at: now, for: untold.isEmpty && (isTelling || spoken || isYourTurn || session.state.isWorking) ? (isTelling ? 12 : 4) : 0))
        (dismissedAt, sent) = (now, nil)
        popup.dismiss()
    }

    /// Ends the work, the talking and the questions.
    func stopEverything() {
        listener.stop()
        sent = nil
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
        if flow.isOpen, session.state.talk == .off || session.state.talk == .connecting { callsAgainUntil = now + 20 }
        (report, finished, noteAtWork, stoppingSince, waitsForYou, waitedAt) = ("", [], false, nil, false, -.infinity)
        job.drop()
        sent = nil
        act(flow.close())
        if hadJob { tell("Claude had to start again. What it was working on did not get done") }
    }

    /// Until it has really stopped. A key press can get lost, so it tries again.
    func checkStopping(_ state: Session.State) {
        guard let since = stoppingSince else { return }
        if !state.isWorking { stoppingSince = nil; stoppedUntil = now + 1; log("stopped") }
        else if now - since > 10 { stoppingSince = nil; tell("It did not stop. Show its screen to end it there", hasMore: true) }
        else if now - stoppedAt > 2.5 { stoppedAt = now; if now - since > 2 { session.stopWork() } }
    }
}
