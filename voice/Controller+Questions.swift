import Foundation

/// Questions that wait for you.
extension Controller {
    // Permissions. The voice of the call notices them by itself and asks, but it cannot take the answer. So our own ears do,
    // once it has finished. The Mac's voice is only there for when there is no call that could.

    func askPermission() {
        listener.stop()
        guard !permissions.waiting.isEmpty else { return askedAt = nil }
        permissions.beginAsking()
        needsOwnVoice = false
        log("asks: \(permissions.question)")
        act(flow.close())
        (askedAt, hasSpoken) = (now, session.state.talk != .speaking && now - startedTalking < 1.5)
    }

    func checkPermission(_ state: Session.State) {
        guard let since = askedAt, !microphone.isPaused else { return }
        if state.talk == .speaking {
            if relayed?.sentAt != nil || startedTalking == relaySpeech { (askedAt, needsOwnVoice) = (now, true) }  // it says what the app wrote, so a yes would be about that
            else if permissions.isOwn { if !listener.isAsking { askedAt = now } }  // it talks about something else
            else if startedTalking > since - 1.5 || now - since > 2 { hasSpoken = true }  // it often knows before we do. Else it still says something older
            if listener.isListening { listener.stop() }  // or it takes the words of the call for yours
        } else if hasSpoken {
            if !listener.isAsking, -callSpokeAt.timeIntervalSinceNow > (isSpeakerLate ? 1.2 : 0.5) { listener.wait(for: answered) }
        } else if !listener.isAsking, now - since > Self.patience || state.talk == .off {
            if canTell, !permissions.isOwn, !needsOwnVoice {
                log("Claude does not ask, so only the pop-up does")
                Chime.play()
                return hasSpoken = true
            }
            log("the Mac asks")
            listener.ask(permissions.question, then: answered)
        }
    }

    /// Claude has said why it stopped. Once you are there again, it goes on with it, and asks you then.
    func checkLock() {
        let was = isLocked
        isLocked = Lock.isOn
        permissions.lock()
        if isLocked { dropHold() }
        guard was, !isLocked, let since = lockedOutAt else { return }
        lockedOutAt = nil
        guard now - since < 3_600 else { return }  // by then it is about something else
        log("unlocked, so Claude goes on")
        session.note("\(Relay.mark), which I did not type: my Mac is unlocked now. If it still makes sense, go on with what you needed a yes for. I am asked again.")
    }

    /// While a question waits for you, Claude's screen does not say that it works. But its work is not over: it goes on right after.
    func isAtWork(_ state: Session.State) -> Bool {
        let waited = waitsForYou, isClaudes = !permissions.waiting.isEmpty && !permissions.isOwn
        waitsForYou = isClaudes || wasBusy && (state.needsClick || !permissions.waiting.isEmpty)
        if waitsForYou { waitedAt = now }
        if waited, !waitsForYou, stoppingSince == nil, waitedAt > 0 {  // answered, so show again that it works
            hidesWork = false
            if !job.isOpen, !noteAtWork { job.start(at: now) }
        }
        if state.isWorking, !waitsForYou { waitedAt = -.infinity }
        return state.isWorking || waitsForYou || now - waitedAt < 2
    }

    func answered(_ yes: Bool) {
        log("answer: \(yes ? "yes" : "no")")
        permissions.answer(yes)
    }

    /// Whether it may use an app only stands on Claude's screen. You are asked like for everything else, and your answer is typed there.
    func checkScreenQuestion(_ state: Session.State) {
        let new = state.needsClick ? ScreenQuestion(session.lines) : nil
        guard new != screenQuestion?.question else { return }
        if let old = screenQuestion { screenQuestion = nil; permissions.drop(old.id) }
        guard let new else { return }
        if new.isWarning, settings.hasJustAgreed {
            log("you have just said yes to that")
            (screenQuestion, settings.agreedAt) = ((new, .min, now), .distantPast)
            return session.answer(new, true)
        }
        let id = permissions.ask(Step(title: new.title, detail: new.detail), isOnScreen: true) { [weak self] yes in
            self?.screenQuestion?.answeredAt = self?.now
            self?.session.answer(new, yes)
            if yes, !new.names.isEmpty { self?.settings.allowed(new.names) }
        }
        screenQuestion = (new, id, nil)
    }

    /// Some questions of Claude only take a key on its own screen. Bring it to the front, and say so.
    func checkClick(_ state: Session.State) {
        let isAnswered = now - (screenQuestion?.answeredAt ?? -.infinity) < 5  // it takes a moment until it is gone
        guard state.needsClick, permissions.waiting.isEmpty, !isAnswered else {
            if state.needsClick || !window.isForQuestion { clickGoneAt = nil } else { clickGoneAt = clickGoneAt ?? now }
            if let gone = clickGoneAt, now - gone > 1.2 { window.closeQuestion(); clickGoneAt = nil }  // the next question may come right behind it
            return (clickSince, clickShown, clickTold) = (nil, false, false)
        }
        clickGoneAt = nil
        clickSince = clickSince ?? .now
        if state.talk == .speaking || !settings.isSetUp { clickTold = true }  // in the setup you are looking at it
        if !clickTold, !canTell, !microphone.isPaused, state.talk == .off || -clickSince!.timeIntervalSinceNow > Self.patience {
            clickTold = true
            macSays("There is a question on the screen that only you can answer.")
        }
        guard !clickShown, -clickSince!.timeIntervalSinceNow > 1.5 else { return }
        clickShown = true
        log("needs a click")
        window.showQuestion()
        Chime.play()
    }

    /// macOS asks something itself. Claude cannot know, so the app tells it, and it tells you.
    func checkSystemQuestion() {
        guard SystemQuestion.isOpen() else {
            if let systemNote, note == systemNote { note = nil }
            if let systemNote, relayed?.words == systemNote { dropRelay() }
            return (systemAsks, systemNote, systemUnsaid) = (false, nil, nil)
        }
        if !systemAsks {
            systemAsks = true
            Task {
                let words = await SystemQuestion.words()
                guard systemAsks else { return }
                tell(words)
                (systemNote, systemUnsaid) = (words, words)
            }
        }
        guard let words = systemUnsaid, session.state.talk != .speaking, !microphone.isTalking, !listener.isAsking, askedAt == nil, !microphone.isPaused else { return }
        systemUnsaid = nil
        relay(words, note: Relay.say(words))
    }
}
