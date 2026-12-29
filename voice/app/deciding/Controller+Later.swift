import Foundation

/// Work that ends later, in the background. Claude Code tells the voice that you did not start it, and then it says "something came in,
/// from a message that you did not type". Measured with real calls, and no instruction changes it. So that sentence is held back, and
/// the voice gets the plain result to say, as it does for others.
extension Controller {
    func endsLater() {
        log("work ends later")
        guard !isYourTurn else { return }  // you are talking, and that comes first
        (laterSince, laterText) = (now, nil)
        act(flow.dismiss(at: now, for: 300))
    }

    func checkLater(_ state: Session.State) {
        guard let since = laterSince else { return }
        if calledAt > since { return letLaterGo() }  // you called, so nothing is held back any more
        guard let text = laterText else { return now - since > 300 ? letLaterGo() : () }
        let hasTalked = startedTalking > laterEndedAt - 1.5 && now - talkedAt > 0.4
        // talk: a wireless speaker is still playing when the call has ended its sentence
        guard talk != .speaking, state.talk != .speaking, hasTalked || state.talk == .off || now - laterEndedAt > 7 else { return }
        if Briefing.isNothing(text) {  // a watch that only goes on. What the voice says to it stays silent too
            log("nothing new, so nobody is told")
            (laterSince, laterText) = (nil, nil)
            if !flow.isSilentUntilCalled { flow.expectResult() }
            act(flow.close())
            return flow.hush(at: now, for: 12)  // not dismissed: what the app has to tell meanwhile is heard
        }
        letLaterGo()
        if !text.isEmpty { relay(text, note: Relay.result(text)) }
    }

    private func letLaterGo() {
        (laterSince, laterText) = (nil, nil)
        flow.expectResult()
    }
}
