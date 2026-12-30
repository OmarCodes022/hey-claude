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
        let areTalking = isYourTurn || listener.isAsking || now - (askedAt ?? -.infinity) < 30 || talk == .speaking && !flow.isSilent  // on a late speaker, a moment longer
        if areTalking { talkedTogetherAt = now }
        quieter.isOn = now - talkedTogetherAt < 0.5  // not on and off between two sentences
        quieter.follow()
        microphone.music.echo.isResting = quieter.isWorking
    }

    /// Step aside when a meeting or a recording starts: measured, an open call makes the microphone 24 dB quieter there, even a muted one.
    /// Afterwards the call comes back at once if there is still work, so that the result does not have to wait for it.
    func checkOtherApps() {
        let recording = OtherApps.recording()
        if !recording.isEmpty { recordedAt = .now }
        if let until = pausedUntil, until <= .now { pausedUntil = nil }
        let isPaused = pausedUntil != nil || -recordedAt.timeIntervalSinceNow < 2  // apps often stop and start again
        if isPaused, microphone.isPaused, session.state.talk != .off { session.hangUp() }  // it was just starting
        guard isPaused != microphone.isPaused else { return }
        log(pausedUntil != nil ? "paused" : isPaused ? "microphone is used by \(recording)" : "listening again")
        microphone.isPaused = isPaused
        menuBar.isPaused = isPaused || deafness != nil
        if isPaused { act(flow.close()); session.hangUp() }
        else if job.isOpen, untold.isEmpty, relayed == nil, session.state.talk == .off, session.state.isReady {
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
        let new = (flow.isPush ? nil : microphone.dead).map {  // in push to talk only the call has to hear you
            "No sound comes from \($0). Is the lid closed, or is it muted?" }
        guard (new == nil) != (deafness == nil) else { return }
        if let new { tell(new) } else { log("it hears again"); if note == deafness { note = nil } }
        deafness = new
        menuBar.isPaused = new != nil || microphone.isPaused
    }

    /// more: a button that helps. Show opens Claude's screen, which says more about it.
    /// until: when it is not true any more. Then it goes by itself.
    func tell(_ text: String, more: Popup.Button? = nil, until isOver: (() -> Bool)? = nil) {
        log(text)
        if let lacks, note == Self.lacking(lacks), text != note { self.lacks = nil }  // nobody may have seen it yet, so it comes again
        (note, popup.more) = (text, more)
        noteEnds = isOver.map { (text, $0) }
        if NSWorkspace.shared.isVoiceOverEnabled { NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue]) }
    }

    func log(_ text: String) { print(Self.clock.string(from: .now), text) }
    /// The same everywhere, or a report could not read it.
    private static let clock: DateFormatter = {
        let format = DateFormatter()
        (format.locale, format.dateFormat) = (Locale(identifier: "en_US_POSIX"), "HH:mm:ss")
        return format
    }()
}
