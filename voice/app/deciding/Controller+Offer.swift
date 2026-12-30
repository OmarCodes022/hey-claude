import Foundation

/// A newer version is there: now, later, or not this one. It waits for a moment in which you are at the Mac and nothing else goes on.
extension Controller {
    enum OfferAnswer { case later, skip }
    static let offerLater = 86_400.0, offerAgain = 3_600.0, offerShown = 120.0

    /// One that you have skipped stays away. The one after it comes again.
    nonisolated static func mayOffer(_ version: String, skipped: String?, later: Double?, at date: Double) -> Bool {
        guard version != skipped else { return false }
        return later.map { date >= $0 || $0 > date + 2 * offerLater } ?? true  // a clock that was wrong must not stop it for years
    }

    func checkOffer(_ state: Session.State) {
        guard let offer else { return offerUpdate(state) }
        guard note == offer.text else { return remind(in: Self.offerAgain) }  // something else came, so you may not have read it
        if flow.isOpen || state.talk == .speaking && !flow.isSilent { note = nil; return remind(in: Self.offerAgain) }  // Claude talks by himself, like of work that has ended
        if Self.unused() < 30 { self.offer!.seen += now - offer.at }
        self.offer!.at = now
        if self.offer!.seen > Self.offerShown { note = nil; remind(in: Self.offerLater) }
    }

    private func offerUpdate(_ state: Session.State) {
        guard settings.tellsUpdates, settings.isSetUp, case .newer(let version) = Updates.shared.known, isFree(update),
              Self.mayOffer(version, skipped: settings.skippedVersion, later: settings.offersAgainAt, at: Date.now.timeIntervalSince1970),
              state.isReady, note == nil, popup.state == .hidden, !appWindow.model.isOpen, !isLocked, Self.unused() < 30, canLeave(state) else { return }
        let text: Phrase = "Hey Claude \(version) is there"
        tell(text, more: .update)
        offer = (version, text.english, now, 0)
    }
    private func isFree(_ update: Update) -> Bool { switch update { case .loading, .ready: false; default: true } }

    /// By a button, or by asking for it. Gives back whether there was something to put off.
    @discardableResult func answerOffer(_ answer: OfferAnswer) -> Bool {
        var version = offer?.version
        if version == nil, case .newer(let new) = Updates.shared.known { version = new }
        guard let version else { return false }
        if let offer, note == offer.text { note = nil }
        if answer == .skip { settings.set("skipped_version", version) }
        remind(in: Self.offerLater)
        log(answer == .skip ? "skips version \(version)" : "reminds of version \(version) later")
        return true
    }

    func remind(in seconds: Double) {
        offer = nil
        settings.set("offers_again_at", (Date.now.timeIntervalSince1970 + seconds).rounded())
    }
}
