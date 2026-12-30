import CoreGraphics
import Foundation

/// Claude changes the settings itself when you ask for it, with this app run as "--settings". It asks here, and only here is it done.
extension Controller {
    func option(_ words: [String], answer: @escaping (String) -> Void) {
        let name = words.first { $0 != "offer" }
        if name == "timer" { usesTimers() }
        guard name == nil || name == "mac_access" || name == "update" else { return take(words, answer) }
        Task {
            if name == "update" { _ = await Updates.shared.look(for: 4) } else { await MacAccess.look() }  // it may have changed just now
            take(words, answer)
        }
    }

    private func take(_ words: [String], _ answer: @escaping (String) -> Void) {
        let options = options, words = words.first == "offer" ? Array(words.dropFirst()) : words  // only you decide about the risky ones, so for them it is an offer
        guard let name = words.first else {
            return answer(options.map { "\($0.name) = \($0.now())   (\($0.values)): \($0.about)" }.joined(separator: "\n"))
        }
        guard let option = options.first(where: { $0.name == name }) else { return answer("There is no setting \(name). There are: \(options.map(\.name).joined(separator: ", "))") }
        let value = words.dropFirst().joined(separator: " "), old = option.now()
        guard !value.isEmpty else { return answer("\(name) = \(old)") }
        if let step = option.warning?(value), old != value {
            if isShutOut { return answer("Not changed: the Mac is locked, and this needs a spoken yes. Tell the user to unlock it first, and to ask again.") }
            log("may Claude set \(name) to \(value)?")
            let isTold = canTell && session.state.isWorking  // Claude asks you in his own voice, so he must not wait here for your answer
            permissions.ask(step) { [weak self] yes in
                guard let self else { return }
                let tellsYou = { (words: Phrase) in self.relay(words.text, note: Relay.say(words.text)) }
                guard yes else { return isTold ? tellsYou("You said no, so nothing changed.") : answer("The user said no. \(name) stays \(old).") }
                if name == "permissions", value == "never" { settings.agreedAt = .now }
                change(option, to: value, from: old) { isTold ? tellsYou($0.hasPrefix("Done") ? value == "never" ? "Done. I will not ask you for permission any more." : "Done, that is changed." : Phrase(said: $0, french: shown("That was not accepted, so nothing changed."))) : answer($0) }
            }
            if isTold {
                offeredAt = now
                answer("Nothing has changed yet. The app waits for their yes or no, but it does not ask out loud: you do. End your turn now, and write exactly this and nothing else: "
                    + Step.question(for: [step]).text + " Their answer goes to the app, and a note tells you what came of it.")
            }
            return
        }
        change(option, to: value, from: old, answer)
    }

    private func change(_ option: Option, to value: String, from old: String, _ answer: (String) -> Void) {
        if let problem = option.change(value) { return answer("Not changed. It has to be \(problem).") }
        guard settings.isSaved else { return answer("It counts now, but it could not be saved, so it is gone after a restart. The settings folder may be locked.") }
        log("Claude set \(option.name): \(old) -> \(value)")
        useSettings()
        appWindow.model.objectWillChange.send()
        if option.restarts { restartsSoon = true }
        if let words = option.answer?(value) { return answer(words) }
        answer("Done." + (old.isEmpty ? "" : " \(option.name) was \(old), and is now \(option.now()).") + (option.restarts || option.name == "pause" ? " It counts once this talk is over." : ""))
    }

    /// Nobody wants anything, and nothing has to be told.
    var isIdle: Bool {
        !flow.isOpen && !job.isOpen && untold.isEmpty && relayed == nil && laterRelays.isEmpty && permissions.waiting.isEmpty && !restartsSoon && !noteAtWork && pausesSoon == nil && sent == nil
    }

    func checkTidy(_ state: Session.State) {
        if session.tidyUp(isQuiet: isIdle) { log("sums up the long conversation") }
    }

    /// Seconds since somebody touched the Mac. Another one in tests.
    static var unused = { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!) }

    /// Starting a call is the longest wait of all. So in push to talk it is there before you press the key, for as long as you use the
    /// Mac. And in both ways it takes a short break now and then, to sum up and to be told again how to talk.
    func checkCall(_ state: Session.State) {
        guard isIdle, !microphone.isAway, !isShutOut else { return idleSince = nil }
        let isThere = Self.unused() < 600 && flow.idle == Flow.idle  // not on battery
        idleSince = idleSince ?? now
        if state.talk == .listening, now - idleSince! > 120 {
            if session.needsBreak { log("a short break of the call"); (reopens, idleSince) = (true, nil); session.hangUp() }
            else if flow.isPush, !isThere { log("nobody is there"); idleSince = nil; session.hangUp() }
        } else if session.canCall, !session.needsBreak, reopens || flow.isPush && isThere, now - openedAt > 60 {
            (openedAt, reopens) = (now, false)
            log("opens the call in advance")
            session.startCall()
        }
    }

    /// Nobody talks, works or waits for a word.
    func isQuiet(_ state: Session.State) -> Bool {
        !state.isWorking && behind.jobs.isEmpty && (state.talk == .off || state.talk == .listening && -callSpokeAt.timeIntervalSinceNow > 3 && -saidAt.timeIntervalSinceNow > 3) && !flow.isOpen && untold.isEmpty && relayed == nil && permissions.waiting.isEmpty
    }

    /// Claude itself asked for it, so not before it has told you.
    func checkSoon(_ state: Session.State) {
        guard restartsSoon || pausesSoon != nil, isQuiet(state) else { return }
        if restartsSoon {
            log("starts Claude again with the new settings")
            restartsForYou = true
            if startsFresh { session.startFresh() } else { accessChanged() }
            (restartsSoon, startsFresh) = (false, false)
        }
        if let pausesSoon { log("pauses"); pause(until: pausesSoon.end) }
        pausesSoon = nil
    }
}
