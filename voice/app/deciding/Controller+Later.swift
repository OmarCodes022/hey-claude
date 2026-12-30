import Foundation

/// Work that ends later, in the background. Claude Code tells the voice that you did not start it, and then it says "something came in,
/// from a message that you did not type". Measured with real calls, and no instruction changes it. So that sentence is held back, and
/// the voice gets the plain result to say, as it does for others.
extension Controller {
    func endsLater() {
        log("work ends later")
        // It often ends right after he has answered something else. That answer is yours first, and nobody has told it yet.
        if laterSince == nil, !noteAtWork, !(finished + [report]).joined().isEmpty {
            untold = (finished + [report]).filter { !$0.isEmpty }.joined(separator: " ")
            job.done(at: reportedAt)
        }
        if laterSince != nil, laterText == nil { laterText = (finished + [report]).filter { !$0.isEmpty }.joined(separator: " ") }  // that of the one before
        (report, finished, noteAtWork) = ("", [], false)  // what comes now is about this one, also when he was at a note
        if let text = laterText, !Briefing.isNothing(text), !text.isEmpty { laterTexts.append(text) }  // two in a row: none may be lost
        (laterSince, laterText) = (now, nil)
        laterWaits = tellsOther || isYouTalking  // that comes first
        if !laterWaits { getsResult() }
    }

    /// What Claude Code begins by itself, the voice of the call calls "something that came in". So for one of your jobs the app ends that turn at once and asks
    /// in your place. See Controller+Held for what comes then.
    private func getsResult() {
        let isAlone = Self.isAlone(isLocked: isLocked, unused: Self.unused(), sinceCall: now - max(calledAt, jobAt)), text = laterText ?? ""
        guard now - endedJobAt < 40, session.state.talk == .listening, !isAlone, !session.state.needsClick, permissions.waiting.isEmpty, !Briefing.isNothing(text) else { return act(flow.dismiss(at: now, for: 300)) }
        (laterSince, laterText, laterTexts, laterWaits, laterSaid) = (nil, nil, [], false, "")
        holdResult(text)
    }

    /// Open ears alone are no talk: after his answers they open by themselves.
    private var isYouTalking: Bool { flow.isHeld || sent != nil || flow.isOpen && (popup.isVoice || now - calledAt < 5 || session.state.talk == .thinking) }

    /// He tells the answer before, or is about to. You hear all of it.
    private var tellsOther: Bool { !untold.isEmpty || relayed?.sentAt != nil || session.state.talk == .speaking && !flow.isSilent }

    /// "Something just came in", and that you did not ask for it. Only the voice of the call says so, and nothing keeps it from that.
    nonisolated static func isOdd(_ text: String) -> Bool {
        text.range(of: #"^(so,? |oh,? |okay,? |by the way,? )?(((something|(a|an|another|the) (\w+ )?(message|update|note|result|report))( else| new)?( has)?( just)? (came|come|arrived|popped)( up| in)\b)|(there['\x{2019}]s|there is) (a|something) (new|message|reply)|quelque chose (vient d['\x{2019}]|est ))"#, options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// It came late, so the app has asked for the plain result already, and that comes next. The odd one is not heard.
    func silenceOdd() {
        guard session.state.talk == .speaking, !flow.isSilent, relayed != nil || relaySpeech == startedTalking || now - askedWhatAt < 40 else { return }
        log("silences an odd sentence")
        if relayed == nil, var again = toldRelay { again.sent(at: now); relayed = again }  // that was not it yet
        (oddSince, relaySpeech) = (startedTalking, -1)
        act(flow.dismiss(at: now, for: 60))
    }

    func checkLater(_ state: Session.State) {
        if let since = oddSince, state.talk != .speaking || startedTalking > since { oddSince = nil; flow.speakUp() }
        guard let since = laterSince else { return }
        if calledAt > since { return letLaterGo(isCalled: true) }  // you called, so nothing is held back any more
        if laterWaits {
            guard !tellsOther && !isYouTalking && -callSpokeAt.timeIntervalSinceNow > 0.7 || now - since > 30 else { return }  // he takes a breath between two sentences
            (laterWaits, laterEndedAt) = (false, max(laterEndedAt, now))
            if let text = laterText, Self.isIn(laterSaid, text) { comesBack(); return letLaterGo() }  // he has told it with your answer
            if laterTexts.isEmpty { getsResult() } else { act(flow.dismiss(at: now, for: 300)) }
            if laterSince == nil { return }
        }
        guard let text = laterText else { return now - since > 300 ? letLaterGo() : () }
        let hasTalked = startedTalking > laterEndedAt - 1.5 && now - talkedAt > 0.4
        // talk: a wireless speaker is still playing when the call has ended its sentence
        guard talk != .speaking, state.talk != .speaking, hasTalked || state.talk == .off || now - laterEndedAt > 7 else { return }
        let words = (laterTexts + [text]).filter { !$0.isEmpty && !Briefing.isNothing($0) && !Self.isIn(laterSaid, $0) }.joined(separator: " ")
        if words.isEmpty, !laterSaid.isEmpty { return letLaterGo() }  // he has told it with your answer
        if words.isEmpty, Briefing.isNothing(text) {  // a watch that only goes on. What the voice says to it stays silent too
            log("nothing new, so nobody is told")
            sign.forget()
            (laterSince, laterText, laterSaid) = (nil, nil, "")
            if !flow.isSilentUntilCalled { flow.expectResult() }
            act(flow.close())
            return flow.hush(at: now, for: 12)  // not dismissed: what the app has to tell meanwhile is heard
        }
        letLaterGo()
        if !words.isEmpty { relay(words, note: Relay.result(words)) }
    }

    /// Whether he has said it already, in other words: most of the longer ones, and every number.
    nonisolated static func isIn(_ said: String, _ text: String) -> Bool {
        func parts(_ t: String) -> Set<String> { Set(t.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { $0.count > 3 || $0.contains(where: \.isNumber) }) }
        let want = parts(text), got = parts(said)
        return !want.isEmpty && want.filter { $0.contains(where: \.isNumber) }.isSubset(of: got) && want.intersection(got).count * 5 >= want.count * 3
    }

    /// isCalled: he has not told what was ready, so it comes after what you say now.
    private func letLaterGo(isCalled: Bool = false) {
        let words = (laterTexts + [laterText ?? ""]).filter { !$0.isEmpty && !Briefing.isNothing($0) }.joined(separator: " ")
        (laterSince, laterText, laterTexts, laterWaits, laterSaid) = (nil, nil, [], false, "")
        if isCalled, !words.isEmpty { relay(words, note: Relay.result(words)) }
        flow.expectResult()
    }
}
