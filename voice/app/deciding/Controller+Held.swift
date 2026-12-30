import Foundation

/// The result of a job behind, until you hear it in plain words. Measured in real calls: when the app cuts off the turn that Claude Code has begun, and asks,
/// it is told after 4 s, mostly in plain words. When it is not, he says "something just came in" after about 9 s. So he is silent until his words are there,
/// and an odd sentence stays silent: then he gets the plain result to say.
extension Controller {
    /// words: the result, when his turn is over already. Then there is nothing to cut off, and he is about to speak.
    func holdResult(_ words: String) {
        act(flow.dismiss(at: now, for: 300))
        (held, heldLine) = (now, nil)
        trim.expect(words, at: now)
        guard words.isEmpty else { (untold, reportedAt) = (words, now); return }
        log("asks what came of it")
        cutAndAsk(until: now + 2, mine: requests)
        job.start(at: now)
        (jobAt, askedWhatAt) = (now, now)
    }

    /// mine: a new request that gets to him meanwhile is not cut off.
    private func cutAndAsk(until end: Double, mine: Int, cutAt: Double? = nil) {
        guard held != nil, requests == mine else { return }
        let isBusy = session.state.isBusy
        if now > end || cutAt != nil && !isBusy { return session.note(Relay.whatCame) }
        if isBusy, cutAt.map({ now - $0 > 0.6 }) ?? true {
            session.stopWork()
            return again(until: end, mine: mine, cutAt: now)
        }
        again(until: end, mine: mine, cutAt: cutAt)
    }
    private func again(until end: Double, mine: Int, cutAt: Double?) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in self?.cutAndAsk(until: end, mine: mine, cutAt: cutAt) }
    }

    func checkHeld(_ state: Session.State) {
        guard let since = held else { return }
        if calledAt > since { return held = nil }  // from now on you hear all
        if state.talk == .off { held = nil; return relayHeld() }
        if state.talk == .speaking, startedTalking > since {
            let line = heldLine.flatMap { $0.at > startedTalking - 0.7 ? $0.text : nil }
            guard line != nil || now - startedTalking > 1.2 else { return }
            if let line, Self.isOdd(line) {
                log("silences an odd sentence")
                (held, oddSince) = (nil, startedTalking)
                return relayHeld()
            }
            (held, wasSilent) = (nil, false)
            comesBack()
            return flow.speakUp()
        }
        guard now - since > 25, state.talk == .listening, !state.isWorking else { return }
        held = nil
        flow.speakUp()
        relayHeld()
    }

    private func relayHeld() {
        let words = untold.isEmpty ? (finished + [report]).filter { !$0.isEmpty }.joined(separator: " ") : untold
        (untold, report, finished) = ("", "", [])
        job.drop()
        if !words.isEmpty { relay(words, note: Relay.result(words)) } else { flow.expectResult() }
    }
}
