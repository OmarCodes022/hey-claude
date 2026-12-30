import AppKit

/// Holding the talk key. In push to talk that is the only way, and in hands free it is there as well, for that one time.
extension Controller {
    /// Acts at once, like the name. How long it stays down only decides what letting go does.
    func talkPressed() {
        let isNew = talkKey.press(at: now)
        if !isNew, flow.isPush || flow.isHeld { return }
        called()
        checkHold()
    }

    func talkReleased() {
        guard talkKey.isDown else { return }
        takeHold()  // it can have become long since the last look
        let isMeant = !talkKey.isSpent && (flow.isPush || talkKey.isLong(at: now))
        talkKey.release()
        keys.holdsTalk(false)
        if flow.isHeld {
            let wasCutting = flow.isSilent
            act(flow.letGo(at: now, wasHeard: hold.wasHeard))
            if hold.wasHeard { log("let go"); unheard.letGoAt = now; (sent, awaitsSince) = ((now, hold.hasVoice), hold.hasVoice ? now : nil) } else if !wasCutting { letGoTooEarly() }
        } else if isMeant, callsAgainUntil > now {  // Claude was only starting
            callsAgainUntil = 0
            letGoTooEarly()
        }
    }

    /// It was the beginning of another shortcut, so it never happened.
    func talkSpoiled() {
        talkKey.release()
        keys.holdsTalk(false)
        callsAgainUntil = 0
        if flow.isOpen, [.connecting, .off].contains(session.state.talk) { session.hangUp() }
        act(flow.close())
    }

    /// The Mac sleeps, is locked, or belongs to somebody else now. Nobody holds a key then.
    func dropHold() { if talkKey.isDown { log("the key does not count any more"); talkReleased() } }

    /// Call this often.
    func checkHold() {
        guard talkKey.isDown else { return }
        if talkKey.isLost(isPressed: keys.isTalkPressed) { log("its end got lost"); return talkReleased() }
        takeHold()
    }

    /// Apart from the look at the keyboard: letting go comes here too, and would otherwise find that the key is up, and let go again without end.
    private func takeHold() {
        if talkKey.isHolding, !flow.isHeld { talkKey.spend(); keys.holdsTalk(false) }  // dismissed, or something else came first
        guard !talkKey.isSpent, flow.isOpen, !flow.isHeld, flow.isPush || talkKey.isLong(at: now) else { return }
        flow.hold(at: now)
        talkKey.hold()
        (hold, unheard) = ((false, false), (-1, "", 0, 0))
        keys.holdsTalk(true)
    }

    /// From letting go until it answers it is still your turn, although the ears are closed.
    func checkSent(_ state: Session.State) {
        guard let sent else { return }
        let isOver = ![.listening, .thinking].contains(state.talk) || state.talk == .listening && now - sent.at > Self.patienceForSent
        if isOver || flow.isHushed || job.isOpen && jobAt > sent.at || flow.isOpen && !flow.isByHand || flow.isHeld { self.sent = nil }
    }
    static let patienceForSent = 4.0

    /// Until you hear an answer, the pop-up says that it is coming: whatever the call does meanwhile, and however long it takes.
    func checkAwaited(_ state: Session.State) {
        guard let since = awaitsSince else { return }
        let isAnswered = state.talk == .speaking && !flow.isSilent && !silencer.isOn
        if isAnswered || flow.isHushed || dismissedAt > since || stoppingSince != nil || now < stoppedUntil || flow.isOpen && !flow.isByHand || flow.isHeld { return awaitsSince = nil }
        guard now - since > Self.patienceForAnswer, !state.isWorking, !job.isOpen, relayed == nil, laterRelays.isEmpty else { return }
        awaitsSince = nil
        let end = now + 6
        tell("No answer came. Hold \(keys.shortcuts[.talk]?.label ?? "the key") and try again", until: { [weak self] in self.map { $0.now > end } ?? true })
    }
    static let patienceForAnswer = 20.0

    /// The call decides by itself when you are done, and answered in a pause. If nothing new comes after you let go, it says that once more.
    func checkUnheard(_ state: Session.State) {
        guard !unheard.words.isEmpty, unheard.letGoAt > 0, !flow.isByHand else { return }
        if startedTalking > unheard.letGoAt || dismissedAt > unheard.letGoAt || job.isOpen || flow.isOpen { return unheard = (-1, "", 0, 0) }
        guard state.talk == .listening else { return }  // it still says it, to nobody
        let hasGoneOn = unheard.voiceAt > unheard.since + 1  // then it answers that by itself
        guard now - max(unheard.letGoAt, talkedAt) > (hasGoneOn ? 4 : 1) else { return }
        log("says again what nobody heard")
        relay(unheard.words, note: Relay.again(unheard.words))
        (sent, unheard) = (nil, (-1, "", 0, 0))
    }
    var isYourTurn: Bool { flow.isOpen || sent != nil }

    func letGoTooEarly() {
        if session.state.needsLogin { return askToSignIn() }  // holding it longer would not help
        let end = now + 4
        tell("You let go before it could hear you. Hold \(keys.shortcuts[.talk]?.label ?? "the key") until you are done", until: { [weak self] in self.map { $0.now > end } ?? true })
    }

    func watchForSleep() {
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.dropHold() } }
        }
        center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.sleepsUntil = .infinity } }
        center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { if let self { self.sleepsUntil = self.now + 3 } } }  // the speaker needs a moment
    }

    /// In push to talk the microphone is only on for what needs it: a call, your yes or no, and the settings.
    func checkNeeds() {
        microphone.isNeeded = !flow.isPush || !microphone.isShared && (flow.isOpen || session.state.talk != .off || askedAt != nil || listener.isAsking || appWindow.model.isOpen)
    }

    /// macOS slows down an app that seems to do nothing. Then it would miss a double tap, and be late for the key.
    func stayQuick(_ isOn: Bool) {
        if isOn, quick == nil { quick = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Waits for a key") }
        else if !isOn, let old = quick { ProcessInfo.processInfo.endActivity(old); quick = nil }
    }
}
