import AppKit

/// Other apps, the microphone and the speaker, and what the app has to say itself.
extension Controller {
    func checkSpeaker() {
        let speaker = Speaker.ofCall
        if speaker != echoes.speaker { echoes = (speaker, 0) }
        isSpeakerLate = Speaker.playsLate(speaker) || echoes.count > 1  // some others do too, and show it
    }

    /// Music and videos are silent while one of you talks. So the microphone hears you, and nothing the Mac plays.
    func keepQuiet() {
        let areTalking = !microphone.isAway && (isYourTurn || listener.isAsking || now - (askedAt ?? -.infinity) < 30 || talk == .speaking && !flow.isSilent)  // never what another app plays in a meeting; on a late speaker, a moment longer
        if areTalking { talkedTogetherAt = now }
        quieter.isOn = now - talkedTogetherAt < 0.5  // not on and off between two sentences
        quieter.follow()
        microphone.music.echo.isResting = quieter.isWorking
    }

    /// No call while a meeting or a recording goes on: measured, an open one makes the microphone 24 dB quieter there, even a muted one.
    /// Its name is still heard, and then it says why it cannot talk.
    /// Afterwards the call comes back at once if there is still work, so that the result does not have to wait for it.
    func checkOtherApps() {
        let recording = OtherApps.recording()
        if !recording.isEmpty { recordedAt = .now }
        if let until = pausedUntil, until <= .now { pausedUntil = nil }
        let isPaused = pausedUntil != nil, isShared = !isPaused && -recordedAt.timeIntervalSinceNow < 2  // apps often stop and start again
        let isAway = isPaused || isShared
        if isAway, microphone.isAway, session.state.talk != .off { session.hangUp() }  // it was just starting
        guard (isPaused, isShared) != (microphone.isPaused, microphone.isShared) else { return }
        log(isPaused ? "paused" : isShared ? "microphone is used by \(recording)" : "listening again")
        if isPaused { microphone.isPaused = true }  // first, so that nothing slips through
        microphone.isShared = isShared
        microphone.isPaused = isPaused
        menuBar.isPaused = isAway || deafness != nil
        if isAway {
            if isShared, flow.isOpen { tellShared() }  // you were just talking
            if listener.isAsking { listener.stop() }  // a yes is for the others now. Afterwards it asks again
            act(flow.close())
            session.hangUp()
            return
        }
        microphone.wake()
        if job.isOpen, untold.isEmpty, relayed == nil, session.state.talk == .off, session.state.isReady {
            log("the call comes back for the result")
            hasCalledBack = true
            session.startCall()
        }
    }

    func checkPower() {
        microphone.isNight = Chime.isNight
        let isOnBattery = Power.isOnBattery
        flow.idle = isOnBattery ? Flow.idleOnBattery : Flow.idle
        Power.allowSleep(isOnBattery && session.state.talk == .off && !session.state.isWorking && !job.isOpen && behind.young(at: .now).isEmpty && relayed == nil)
    }

    /// For example with the lid closed, which turns off the Mac's own microphone.
    func checkMicrophone() {
        let new = (flow.isPush || microphone.isShared ? nil : microphone.dead).map { name -> Phrase in  // in push to talk only the call has to hear you, and a headset that you mute in a meeting is not broken
            "No sound comes from \(Phrase(key: name)). Is the lid closed, or is it muted?" }
        guard (new == nil) != (deafness == nil) else { return }
        if let new { tell(new) } else { log("it hears again"); if note == deafness { note = nil } }
        deafness = new?.english
        menuBar.isPaused = new != nil || microphone.isAway
    }

    /// more: a button that helps. Show opens Claude's screen, which says more about it.
    /// until: when it is not true any more. Then it goes by itself.
    func tell(said text: String, more: Popup.Button? = nil, until isOver: (() -> Bool)? = nil) {
        log(text)
        if let lacks, note == Self.lacking(lacks), text != note { self.lacks = nil }  // nobody may have seen it yet, so it comes again
        (note, popup.more) = (text, more)
        noteEnds = isOver.map { (text, $0) }
        if NSWorkspace.shared.isVoiceOverEnabled { NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [.announcement: shownNote ?? text, .priority: NSAccessibilityPriorityLevel.high.rawValue]) }
    }

    func log(_ text: String) { print(Self.clock.string(from: .now), text) }
    /// The same everywhere, or a report could not read it.
    private static let clock: DateFormatter = {
        let format = DateFormatter()
        (format.locale, format.dateFormat) = (Locale(identifier: "en_US_POSIX"), "HH:mm:ss")
        return format
    }()
}
