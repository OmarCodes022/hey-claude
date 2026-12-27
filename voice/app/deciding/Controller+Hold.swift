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
        checkHold()  // it can have become long since the last look
        let isMeant = !talkKey.isSpent && (flow.isPush || talkKey.isLong(at: now))
        talkKey.release()
        keys.holdsTalk(false)
        if flow.isHeld {
            let wasCutting = flow.isSilent
            act(flow.letGo(at: now, wasHeard: hold.wasHeard))
            if hold.wasHeard { log("let go"); sent = (now, hold.hasVoice) } else if !wasCutting { letGoTooEarly() }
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
        if talkKey.isHolding, !flow.isHeld { talkKey.spend(); keys.holdsTalk(false) }  // dismissed, or something else came first
        guard !talkKey.isSpent, flow.isOpen, !flow.isHeld, flow.isPush || talkKey.isLong(at: now) else { return }
        flow.hold(at: now)
        talkKey.hold()
        hold = (false, false)
        keys.holdsTalk(true)
    }

    /// From letting go until it answers it is still your turn, although the ears are closed.
    func checkSent(_ state: Session.State) {
        guard let sent else { return }
        let isOver = ![.listening, .thinking].contains(state.talk) || state.talk == .listening && now - sent.at > Self.patienceForSent
        if isOver || job.isOpen && jobAt > sent.at || flow.isOpen && !flow.isByHand || flow.isHeld { self.sent = nil }
    }
    static let patienceForSent = 4.0
    var isYourTurn: Bool { flow.isOpen || sent != nil }

    func letGoTooEarly() {
        if session.state.needsLogin { return askToSignIn() }  // holding it longer would not help
        let end = now + 4
        tell("You let go before it could hear you. Hold \(keys.shortcuts[.talk]?.label ?? "the key") until you are done", until: { [weak self] in self.map { $0.now > end } ?? true })
    }

    func watchForSleep() {
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.dropHold() } }
        }
    }

    /// In push to talk the microphone is only on for what needs it: a call, your yes or no, and the settings.
    func checkNeeds() {
        microphone.isNeeded = !flow.isPush || flow.isOpen || session.state.talk != .off || askedAt != nil || listener.isAsking || appWindow.model.isOpen
    }

    /// macOS slows down an app that seems to do nothing. Then it would miss a double tap, and be late for the key.
    func stayQuick(_ isOn: Bool) {
        if isOn, quick == nil { quick = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Waits for a key") }
        else if !isOn, let old = quick { ProcessInfo.processInfo.endActivity(old); quick = nil }
    }
}
