import Foundation

/// Simple wishes, done by the Mac itself when the call hands them to Claude. He only learns that it is done.
extension Controller {
    static let sameTopic = 60.0, silence = 12.0  // his voice comes up to 7 seconds after it

    /// "Next one" can be about anything. It is the music when music plays, and Claude has not talked of something just now.
    private func isAboutThis(_ text: String) -> Bool { !Wishes.isUnclear(text) || now - heardHimAt > Self.sameTopic && doer.isLoud() }

    /// Your words on their way to Claude. nil: he does it himself. On a locked Mac he always does: whether it may work then is his switch too, and that
    /// one cannot be read here.
    func prompted(_ text: String) async -> String? {
        if session.doneItself == text.trimmingCharacters(in: .whitespacesAndNewlines) { session.doneItself = nil }  // from an earlier time
        guard settings.actsItself, !Lock.isOn, askedAt == nil, !text.hasPrefix(Relay.mark), let wish = Wish(text), isAboutThis(text) else { return nil }
        let since = now, outcome = await fulfil(wish)
        if outcome != .done { flow.unhush() }  // the one before was done, and this one gets an answer
        switch outcome {
        case .done: return isDone(wish, text, since: since)
        case .tried: return "The Hey Claude app has just tried this, and cannot tell whether it worked. Look first, and do it only if it has not happened."
        case .no: return nil
        }
    }

    private func isDone(_ wish: Wish, _ text: String, since: Double) -> String {
        show(wish)
        (session.doneItself, doneWords) = (text.trimmingCharacters(in: .whitespacesAndNewlines), (wish.done, now))
        if saidMoreAt < since {  // else what you said meanwhile needs its answer
            flow.hush(at: now, for: Self.silence, since: since)  // you see and hear that it is done
            if wish.isToHear { closeForMusic() }
        }
        let how = wish == .next ? "has sent this to the player already" : "has done this already, and it worked"  // no player tells what it plays
        return "The Hey Claude app \(how): \(wish.done). For this sentence use no tool, and do it not again. Answer it only with: \(wish.done). If you were in the middle of something else, go on with that."
    }

    /// Open ears keep the music silent. But you may be going on, so then they get a moment more: with a television in the room they would never close.
    private func closeForMusic() {
        let since = now
        if microphone.quietFor > 0.3 { if !flow.isByHand { act(flow.close()) }; return }
        Task {
            while microphone.quietFor < 0.7, now - since < 4 { try? await Task.sleep(for: .seconds(0.2)) }
            if !flow.isByHand, calledAt < since, saidMoreAt < since { act(flow.close()) }
        }
    }

    /// What Claude writes to it. You know it already, and it must not take the place of a result.
    func isAboutWish(_ text: String) -> Bool {
        guard let (words, at) = doneWords, now - at < 30 else { return false }
        let isIt = Wish.plain(text).hasSuffix(Wish.plain(words)) && text.split(separator: " ").count <= words.split(separator: " ").count + 1
        if isIt { doneWords = nil }
        return isIt
    }

    private var doer: Doer { Doer(isLoud: Doer.hears ?? { [weak self] in self?.hearsMusic ?? false }) }

    private func fulfil(_ wish: Wish) async -> Doer.Outcome {
        let since = now, outcome = await doer.fulfil(wish)
        log("a simple wish: \(wish), \(outcome == .done ? "done" : outcome == .tried ? "not sure, so Claude looks" : "not done, so Claude does it") after \(((now - since) * 100).rounded() / 100) s")
        return outcome
    }

    /// Music or a video, without the voice of Claude. Usually it is looked for once a second, which is too seldom for somebody who waits.
    private var hearsMusic: Bool {
        if !microphone.music.isLoud, now - lookedAt > 0.25 { lookedAt = now; OtherApps.look(); microphone.music.follow() }
        return microphone.music.isLoud
    }

    private func show(_ wish: Wish) {
        let end = now + 2
        tell(wish.words, until: { [weak self] in self.map { $0.now > end } ?? true })
    }
}
