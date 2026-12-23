import Foundation

/// What you do: its name, a click, a key, or a spoken word.
extension Controller {
    func called() {
        guard !microphone.isPaused else { return tell("Another app is using the microphone") }
        if let deafness { return tell(deafness) }
        note = nil
        if askedAt != nil {  // first the question that is waiting
            Chime.play()
            return hasSpoken = true
        }
        guard session.state.isReady || session.state.talk != .off else { return tell("Claude is still starting") }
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
        if session.state.talk == .connecting { session.hangUp() }
        // It may still say something about what came before. But not to hear a result would be as if the work had stopped.
        act(flow.dismiss(at: now, for: untold.isEmpty && (spoken || flow.isOpen || session.state.isWorking) ? 4 : 0))
        dismissedAt = now
        popup.dismiss()
    }

    /// Ends the work, the talking and the questions.
    func stopEverything() {
        listener.stop()
        (note, report, untold) = (nil, "", "")
        job.drop()
        if !permissions.waiting.isEmpty { permissions.answer(false) }
        if session.state.isWorking { stoppingSince = now }
        session.stopWork()
        act(flow.dismiss(at: now, for: 8))
    }

    /// Until it has really stopped. A key press can get lost, so it tries again.
    func checkStopping(_ state: Session.State) {
        guard let since = stoppingSince else { return }
        if !state.isWorking { stoppingSince = nil; stoppedUntil = now + 1; log("stopped") }
        else if now - since > 10 { stoppingSince = nil; tell("It did not stop. Show its screen to end it there", hasMore: true) }
        else if now - stoppedAt > 2.5 { stoppedAt = now; if now - since > 2 { session.stopWork() } }
    }
}
