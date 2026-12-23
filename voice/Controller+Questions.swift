import Foundation

/// Questions that wait for you.
extension Controller {
    // Permissions. The voice of the call notices them by itself and asks, but it cannot take the answer. So our own ears do,
    // once it has finished. The Mac's voice is only there for when there is no call that could.

    func askPermission() {
        listener.stop()
        guard !permissions.waiting.isEmpty else { return askedAt = nil }
        log("asks: \(permissions.question)")
        act(flow.close())
        (askedAt, hasSpoken) = (now, session.state.talk != .speaking && now - startedTalking < 1.5)
    }

    func checkPermission(_ state: Session.State) {
        guard let since = askedAt, !microphone.isPaused else { return }
        if state.talk == .speaking {
            if startedTalking > since - 1.5 || now - since > 2 { hasSpoken = true }  // it often knows before we do. Else it still says something older
            if listener.isListening { listener.stop() }  // or it takes the words of the call for yours
        } else if hasSpoken {
            if !listener.isAsking, -callSpokeAt.timeIntervalSinceNow > (isSpeakerLate ? 1.2 : 0.5) { listener.wait(for: answered) }
        } else if !listener.isAsking, now - since > Self.patience || state.talk == .off {
            if canTell {
                log("Claude does not ask, so only the pop-up does")
                Chime.play()
                return hasSpoken = true
            }
            log("the Mac asks")
            listener.ask(permissions.question, then: answered)
        }
    }

    func answered(_ yes: Bool) {
        log("answer: \(yes ? "yes" : "no")")
        permissions.answer(yes)
    }

    /// Some questions of Claude only take a key on its own screen. Bring it to the front, and say so.
    func checkClick(_ state: Session.State) {
        guard state.needsClick, permissions.waiting.isEmpty else { return (clickSince, clickShown, clickTold) = (nil, false, false) }
        clickSince = clickSince ?? .now
        if state.talk == .speaking { clickTold = true }
        if !clickTold, !canTell, !microphone.isPaused, state.talk == .off || -clickSince!.timeIntervalSinceNow > Self.patience {
            clickTold = true
            macSays("There is a question on the screen that only you can answer.")
        }
        guard !clickShown, -clickSince!.timeIntervalSinceNow > 1.5 else { return }
        clickShown = true
        log("needs a click")
        window.show()
        Chime.play()
    }
}
