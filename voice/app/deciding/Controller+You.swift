import Foundation

/// What you do: its name, a click, a key, or a spoken word.
extension Controller {
    func called() {
        guard hasBegun else { return appWindow.showSetup(at: appWindow.model.step) }
        if let pausedUntil { return tell("Paused until \(Pause.text(pausedUntil))", until: { [weak self] in self?.pausedUntil == nil }) }
        guard !microphone.isShared else { return tellShared() }
        if let deafness, !flow.isPush { return tell(told[deafness] ?? Phrase(key: deafness)) }  // the call has the microphone too, and may well hear you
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
        if session.state.isWorking, permissions.waiting.isEmpty { stepAside() }  // the middle is for what you say now
        (calledAt, hidesWork, stopsUntil) = (now, false, 0)
        act(flow.update(talk, isBusy: session.state.isWorking, isVoice: false, hasJob: job.isOpen, at: now) + flow.called(at: now))
    }

    static let shared = "Another app is using the microphone"
    /// Long enough to read, and then out of the way of the other app: the pop-up itself leaves 2.5 s after it. An offer of an update comes again by itself.
    func tellShared() {
        if note != Self.shared { covered = popup.more == .update ? nil : note.map { ($0, popup.more, noteEnds) } }
        let end = now + 2.5
        tell(Phrase(key: Self.shared), until: { [weak self] in self.map { $0.now > end || !$0.microphone.isShared } ?? true })
    }

    private func leaveShared() {
        uncover()
        if note == nil, !job.isOpen { popup.dismiss() }
    }
    /// What was there before, since nobody may have read it: a timer that rang, a result.
    func uncover() {
        note = nil
        if let covered { (note, popup.more, noteEnds) = covered }
        covered = nil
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
        if askedAt != nil, !microphone.isShared { return nameInQuestion() }  // yes and no need no name, anything else does
        called()
    }

    func press(_ button: Popup.Button) {
        log("pressed \(button.rawValue)")
        switch button {
        case .dismiss: dismiss()
        case .stop: stop()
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
        if note == Self.shared, popup.state == .note { return leaveShared() }
        if putAway() { return }
        endRing()
        if popup.state == .note, job.isOpen, session.state.talk != .speaking { return note = nil }  // only the note, the work is still there
        if let offer, note == offer.text { answerOffer(.later) }
        note = nil
        if popup.state == .working || job.isOpen { hidesWork = true }
        if [.connecting, .off].contains(session.state.talk) { session.hangUp() }
        callsAgainUntil = 0
        let isTelling = listener.isSpeaking && !listener.isAsking || relayed != nil && !(relayed!.isResult && (microphone.isAway || relayed!.sentAt == nil && !relayed!.isShown))  // a result that you have neither seen nor heard still comes. While another app has the microphone, only putAway knows which one you mean
        if isTelling { listener.stop(); dropRelay() }
        // Whatever it still says about what came before. But not to hear a result would be as if the work had stopped.
        act(flow.dismiss(at: now, for: untold.isEmpty ? Flow.untilCalled : 0))
        (dismissedAt, sent, awaitsSince) = (now, nil, nil)
        popup.dismiss()
    }

    /// "Never mind": the newest request was not meant. When nothing is open it only makes him quiet.
    func takeBack() {
        guard untold.isEmpty else { return dismiss() }
        if job.isOpen, session.state.isWorking {
            log("takes the newest request back")
            tookBackAt = now
            guard joined else { return stopEverything() }
            dismiss()  // he is still at an older one, and Escape would end both
            tookBack = true
            return session.note(Relay.takeBack(waiting ?? request))
        }
        // It may run behind already. Something you have set up long ago is not what you mean.
        if let newest = behind.jobs.last, Date.now.timeIntervalSince(newest.since) < 60 { dismiss(); end([newest]) } else { dismiss() }
    }

    /// "Stop" ends the first of these that there is: what rings, what he says or does in front, the one job behind. With several he asks.
    /// isSpoken: he begins to answer the word itself, and that is nothing to stop.
    func stop(isSpoken: Bool = false) {
        if !alarms.rung.isEmpty || now - rangAt < 10 {
            log("ends the ringing")
            rangAt = -.infinity
            endRing()
            laterRelays.removeAll { !$0.isResult }
            if relayed?.isResult == false { dropRelay() }
            note = nil
            act(flow.dismiss(at: now))
            return popup.dismiss()
        }
        let before = isSpoken ? now - 4 : now, works = session.state.isWorking && workBeganAt < before, talks = session.state.talk == .speaking && startedTalking < before
        let isFront = job.isOpen || works || talks || relayed != nil || !permissions.waiting.isEmpty || !untold.isEmpty
        guard !isFront else { return stopEverything() }
        switch behind.meant() {
        case .none: stopEverything()
        case .one(let job):
            if isSpoken { stopSaidAt = now }
            act(isSpoken ? flow.dismiss(at: now, for: 8) : flow.close()); end([job])
        case .which(let jobs):
            let words = shown("Which one should I stop: \(jobs.map { "\u{201C}\($0.title)\u{201D}" }.joined(by: ", or "))?")
            relay(words, note: Relay.say(words))
        }
    }

    /// Only he can end a call or a command that runs behind, by its id.
    func end(_ jobs: [Behind.Job]) {
        log("ends behind: \(jobs.map(\.title))")
        let names = jobs.map { "\u{201C}\($0.title)\u{201D}" }.joined(by: " and ").text
        for job in jobs { endedAt[job.id] = now }
        relay(shown("I could not stop \(names)."), note: Relay.end(jobs.flatMap(\.steps), names))
    }

    /// Ends the work, the talking and the questions. all: also what runs behind.
    func stopEverything(all: Bool = false) {
        endRing()
        timerWish = nil
        listener.stop()
        stopsUntil = session.state.isWorking ? 0 : now + 10
        (sent, awaitsSince) = (nil, nil)
        (note, report, untold, finished, callsAgainUntil) = (nil, "", "", [], 0)
        if [.connecting, .off].contains(session.state.talk) { session.hangUp() }
        let results = all ? [] : ([relayed].compactMap { $0?.sentAt == nil ? $0 : nil } + laterRelays).filter(\.isResult)  // of other jobs: you still hear them
        dropRelay()
        (noteAtWork, laterRelays, waitsForYou, waitedAt) = (false, results, false, -.infinity)
        if results.isEmpty { sign.forget() }
        job.drop()
        if !permissions.waiting.isEmpty { permissions.refuseAll() }
        if session.state.isWorking { stoppingSince = now }
        if all { stoppedAllAt = now }
        session.stopWork(all: all)
        act(flow.dismiss(at: now, for: 8))
        if all, !behind.jobs.isEmpty { end(behind.jobs) }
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
        behind.lostAll(at: .now)
        let lost = behind.due(at: .now)
        guard hadJob || lost != nil else { return }
        let words = [hadJob ? "I had to start again, so what I was working on did not get done." : nil, lost.map { Phrase(said: $0) }].compactMap { $0 }.joined(by: " ")
        tell(words)
        if !restartsForYou { relay(words.text, note: Relay.say(words.text)) }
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
