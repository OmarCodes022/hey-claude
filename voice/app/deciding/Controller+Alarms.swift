import Foundation

/// Timers and reminders. They ring at once, with a sound and in the pop-up, and Claude says what it was for as soon as he can.
extension Controller {
    static var ring = { Chime.ring() }  // another one in tests

    /// Once a second. A sleeping Mac wakes for moments without a screen and without a sound: what is due then rings when it is really awake.
    func checkAlarms() {
        stayAwake(alarms.isSoon)
        alarms.followClock()
        alarms.keep()
        if now < sleepsUntil { guard Self.unused() < 5 else { return }; sleepsUntil = 0 }
        let due = alarms.due
        if !due.isEmpty {
            log("a timer rings")
            Self.ring()
            rangAt = now
            alarms.rung += due
            let end = now + 20
            tell(words(due), until: { [weak self] in self.map { $0.now > end && Controller.unused() < 5 } ?? true })  // it stays until somebody can have read it
        }
        let isMacOnly = pausedUntil != nil || isShutOut  // no call then
        guard !alarms.rung.isEmpty, isMacOnly || !microphone.isAway else { return }  // in a meeting nobody talks into it
        let words = words(alarms.rung)
        alarms.remove(alarms.rung)
        guard isMacOnly else { return relay(words.text, note: Relay.say(words.text)) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in self?.macSays(words.text) }  // after the sound
    }

    /// The voice of the call has a timer of its own, which ends with the call. When you spoke of one and no command for timers follows, the app hands your
    /// words on: Claude finds out what you meant, does it, and says what came of it. When it was only talk, nobody hears of it.
    func checkTimerWish(_ state: Session.State) {
        guard var wish = timerWish else { return }
        let waits = now - wish.saidAt, isAtWork = state.isWorking || job.isOpen
        if let handedAt = wish.handedAt { if now - handedAt > 90 { timerWish = nil }; return }
        if now - wish.firstAt > 120 {  // Claude is not there
            timerWish = nil
            let words: Phrase = "You spoke of a timer, and I may not have set it. Please ask me again if you want one."
            tell(words)
            return relay(words.text, note: Relay.say(words.text))
        }
        guard waits > (isAtWork ? 30 : 10), state.isReady, !noteAtWork, !isYourTurn, state.talk != .speaking, relayed == nil || microphone.isShared, permissions.waiting.isEmpty else { return }
        log("hands on what may be a timer")
        (wish.handedAt, wish.isBetween) = (now, isAtWork)
        timerWish = wish
        if !isAtWork { flow.hush(at: now, for: 30) }  // until there is something to tell
        session.note(Relay.timer(wish.text))
    }

    /// Claude looks for, sets or ends one, so your words have arrived. Only when the app has handed them on, it goes on looking for the same wish coming twice.
    func usesTimers() {
        guard let wish = timerWish else { return }
        if wish.handedAt != nil { timerWish!.isDone = true } else if wish.isOne, wish.saidAt <= jobAt { timerWish = nil }  // not one that you said after this job, or together with another
    }

    private func setTimer(_ text: String) -> String? {
        let wish = timerWish, count = alarms.all.count, problem = alarms.set(text, since: wish?.handedAt == nil ? nil : wish?.date)
        guard let wish, wish.handedAt != nil, alarms.all.count > count else { return problem }
        let words: Phrase = "Your timer is set: \(Alarms.words(alarms.all)).", end = now + 4
        tell(words, until: { [weak self] in self.map { $0.now > end } ?? true })
        if wish.isBetween { relay(words.text, note: Relay.say(words.text)) }  // he is in the middle of something else, and says nothing about it
        return problem
    }

    /// You have seen or heard it.
    func endRing() {
        Chime.endRing()
        if !alarms.rung.isEmpty { alarms.remove(alarms.rung) }
    }

    private func words(_ all: [Alarm]) -> Phrase { all.map { $0.words(at: Alarms.now()) }.joined(by: " ") }

    /// For the last half hour. Before that it may sleep, and rings late when it wakes.
    private func stayAwake(_ isOn: Bool) {
        if isOn, awake == nil { awake = ProcessInfo.processInfo.beginActivity(options: .idleSystemSleepDisabled, reason: "A timer runs") }
        else if !isOn, let old = awake { ProcessInfo.processInfo.endActivity(old); awake = nil }
    }

    var timer: Option {
        Option(name: "timer", about: "their timers, alarms and reminders; the app rings and tells them by itself, whatever happens to this talk", values: "'5m pasta', '1h30m', '18:00 call mum', '2027-01-31 09:00 dentist', 'off pasta', 'off all'",
               now: { [alarms] in alarms.list }, change: { [weak self, alarms] text in
                   text.lowercased().split(separator: " ").first == "off" ? alarms.end(text.dropFirst(3).trimmingCharacters(in: .whitespaces)) : self?.setTimer(text)
               }, answer: { [alarms] text in
                   text.lowercased().hasPrefix("off") ? "Called off: \(Alarms.list(alarms.ended)). Still set: \(alarms.list)." : "Done. Set now: \(alarms.list). The app rings and tells them, so do not wait for it."
               })
    }
}
