import Foundation

/// Questions that wait for you.
extension Controller {
    // Permissions. The voice of the call notices them by itself and asks, but it cannot take the answer. So our own ears do,
    // once it has finished. The Mac's voice is only there for when there is no call that could.

    func askPermission() {
        guard !permissions.waiting.isEmpty else { listener.stop(); return (askedAt, offeredAt, asksAgain) = (nil, nil, false) }
        guard permissions.beginAsking() || askedAt == nil else { return log("one more question, after this one") }
        listener.stop()
        if !permissions.isOwn { offeredAt = nil }
        needsOwnVoice = permissions.hasOthers()  // his voice may be at something else, and your yes would be about that
        log("asks: \(permissions.question)")
        act(flow.close())
        flow.speakUp()  // a wish was done just now, or you had dismissed him, but this is for you
        waitsUntil = nil
        (askedAt, hasSpoken) = (now, !needsOwnVoice && session.state.talk != .speaking && now - startedTalking < 1.5)
    }

    func checkPermission(_ state: Session.State) {
        guard let since = askedAt, !microphone.isAway else { return }
        if state.isWorking { turnEndedAt = now }
        if state.talk == .speaking {
            if needsOwnVoice, !listener.isSpeaking { askedAt = now }  // the question comes when he has finished
            else if relayed?.sentAt != nil || startedTalking == relaySpeech { (askedAt, needsOwnVoice) = (now, true) }  // it says what the app wrote, so a yes would be about that
            else if offeredAt != nil { if !state.isWorking, now - turnEndedAt > 0.4 { hasSpoken = true } }  // before that he only says that he takes care of it
            else if permissions.isOwn { if !listener.isAsking { askedAt = now } }  // it talks about something else
            else if startedTalking > since - 1.5 || now - since > 2 { hasSpoken = true }  // it often knows before we do. Else it still says something older
            if listener.isListening { listener.stop() }  // or it takes the words of the call for yours
        } else if hasSpoken {
            if let waitsUntil, now > waitsUntil { return listener.stop() }  // somebody else may say "okay" much later
            if !listener.isAsking, -callSpokeAt.timeIntervalSinceNow > (isSpeakerLate ? 1.2 : 0.5) {
                if waitsUntil == nil { (waitsUntil, freeUntil) = (now + Self.answerTime, now + Self.wordsTime) }
                listener.wait(for: answered)
            }
        } else if let offeredAt, state.talk != .off, now - max(offeredAt, turnEndedAt) < 10, now - offeredAt < 25 {
            return  // he is about to ask
        } else if offeredAt != nil, !asksAgain, state.isReady, !state.isWorking, session.limitNow == nil {  // something came in between, like another app with the microphone
            if state.talk == .off {
                if now - (callsForRelayAt ?? 0) > Flow.patience { callsForRelayAt = now; log("startCall to ask you"); session.startCall() }
            } else if state.talk == .listening {
                (callsForRelayAt, asksAgain, offeredAt, isLate) = (nil, true, now, false)
                log("Claude asks you again")
                session.note(Relay.question(permissions.question.text))
            }
        } else if !listener.isAsking, now - since > Self.patience || state.talk == .off {
            if canTell, !permissions.isOwn, !needsOwnVoice {
                log("Claude does not ask, so only the pop-up does")
                Chime.play()
                return hasSpoken = true
            }
            log("the Mac asks")
            listener.ask(permissions.question.text, then: answered)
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

    static let wordsTime = 15.0  // seconds in which anything you say is your answer. Later it may be meant for somebody else
    static let answerTime = 60.0  // seconds for a spoken yes. After that it takes the name or a click first
    var isTooLate: Bool { waitsUntil.map { now > $0 } ?? false }

    /// What was for the app does not become work, and nobody hears about it.
    func gotEcho() { if !job.isOpen { noteAtWork = true } }

    /// Its name while a question waits: again you can say anything.
    func nameInQuestion() {
        Chime.play()
        (freeUntil, waitsUntil, hasSpoken) = (now + Self.wordsTime, now + Self.answerTime, true)
    }

    /// Neither a plain yes nor a plain no, so Claude finds out what you mean. It never counts as a yes: if he still needs the same, he asks again.
    func answered(inWords text: String, isNo: Bool) {
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if permissions.isOwn, screenQuestion == nil || screenQuestion!.question.isWarning {  // a question of the app needs a plain yes
            if isNo { answered(false) } else { unclearUntil = now + 4 }
            return
        }
        guard isNo || now < freeUntil && words.split(separator: " ").count > 1 else { return unclearUntil = now + 4 }
        freeUntil = -.infinity
        log("answered in words")
        popup.yours = words
        guard let question = screenQuestion?.question else { return permissions.answer(inWords: words) }
        permissions.answer(false)
        session.say("You asked: \(question.title.text). My answer: \(words)")
    }

    func answered(_ yes: Bool) {
        log("answer: \(yes ? "yes" : "no")")
        freeUntil = -.infinity
        permissions.answer(yes)
    }

    /// Whether it may use an app only stands on Claude's screen. You are asked like for everything else, and your answer is typed there.
    func checkScreenQuestion(_ state: Session.State) {
        var new = state.needsClick ? ScreenQuestion(session.lines) : nil
        if let question = new, let folder = question.folder {
            new = nil  // it is not asked out loud, and stays for a click unless there is nothing to decide
            if !settings.isSetUp, question.isPlainFolder, settings.isOwnEmptyFolder(folder) {
                log("its own new folder, so nothing to ask")
                settings.set("made_folder", nil)  // only once
                clickAnsweredAt = now
                session.answer(question, true)
            }
        }
        guard new != screenQuestion?.question else { return }
        if let old = screenQuestion { screenQuestion = nil; permissions.drop(old.id) }
        guard let new else { return }
        if new.isWarning, settings.hasJustAgreed {
            log("you have just said yes to that")
            (screenQuestion, settings.agreedAt, clickAnsweredAt) = ((new, .min, now), .distantPast, now)
            return session.answer(new, true)
        }
        let id = permissions.ask(Step(title: new.title, detail: new.detail), isOnScreen: true) { [weak self] yes in
            self?.screenQuestion?.answeredAt = self?.now
            self.map { $0.clickAnsweredAt = $0.now }
            self?.session.answer(new, yes)
            if yes, !new.names.isEmpty { self?.settings.allowed(new.names) }
        }
        screenQuestion = (new, id, nil)
    }

    /// Some questions of Claude only take a key on its own screen. Bring it to the front, and say so.
    func checkClick(_ state: Session.State) {
        let isAnswered = now - clickAnsweredAt < 5  // it takes a moment until it is gone, and until then it can look like another one
        guard state.needsClick, permissions.waiting.isEmpty, !isAnswered else {
            if state.needsClick || !window.isForQuestion { clickGoneAt = nil } else { clickGoneAt = clickGoneAt ?? now }
            if let gone = clickGoneAt, now - gone > 1.2 { window.closeQuestion(); clickGoneAt = nil }  // the next question may come right behind it
            return (clickSince, clickShown, clickTold) = (nil, false, false)
        }
        clickGoneAt = nil
        if clickSince == nil { clickSince = .now; flow.speakUp() }  // he tells you of it
        if state.talk == .speaking || !settings.isSetUp { clickTold = true }  // in the setup you are looking at it
        if !clickTold, !canTell, !microphone.isAway, -clickSince!.timeIntervalSinceNow > Self.patience {
            clickTold = true
            macSays(shown("There is a question on the screen that only you can answer."))
        }
        guard !clickShown, -clickSince!.timeIntervalSinceNow > 1.5 else { return }
        clickShown = true
        log("needs a click")
        window.showQuestion()
        Chime.play()
    }

    /// macOS asks something itself. It is shown and said at once, with a sound once more when it stays open. The Mac's voice says it: Claude
    /// waits for the answer without knowing of it, and a note in the chat would cut what it is doing in two.
    func checkSystemQuestion() {
        let isLooking = appWindow.model.isOpen && !session.state.isWorking  // in the settings you press what makes it ask
        guard settings.isSetUp, !isLooking, SystemQuestion.isOpen(whileWorking: session.state.isWorking) else {
            if let systemNote, note == systemNote { note = nil }
            return (systemAsks, systemNote, remindsAt) = (false, nil, nil)
        }
        if !systemAsks {
            systemAsks = true
            Task {
                guard let words = await SystemQuestion.words(), systemAsks else { return }
                tell(words)
                (systemNote, remindsAt) = (words.english, now + 15)
                if session.state.isWorking, session.state.talk != .speaking { macSays(words.text) } else { Chime.play() }
            }
        }
        if let remindsAt, now > remindsAt, session.state.talk != .speaking, !microphone.isTalking {
            self.remindsAt = nil
            Chime.play()
        }
    }
}
