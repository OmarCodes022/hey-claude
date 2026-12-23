import Foundation

/// Other apps, the microphone and the speaker, and what the app has to say itself.
extension Controller {
    func checkSpeaker() {
        let speaker = Speaker.ofCall
        if speaker != echoes.speaker { echoes = (speaker, 0) }
        isSpeakerLate = Speaker.playsLate(speaker) || echoes.count > 1  // some others do too, and show it
    }

    /// Step aside when a meeting or a recording starts: an open call would make it quiet there.
    func checkOtherApps() {
        let recording = OtherApps.recording()
        if !recording.isEmpty { recordedAt = .now }
        let isPaused = -recordedAt.timeIntervalSinceNow < 2  // apps often stop and start again
        guard isPaused != microphone.isPaused else { return }
        log(isPaused ? "microphone is used by \(recording)" : "listening again")
        microphone.isPaused = isPaused
        menuBar.isPaused = isPaused || deafness != nil
        if isPaused { act(flow.close()); session.hangUp() }
    }

    /// For example with the lid closed, which turns off the Mac's own microphone.
    func checkMicrophone() {
        let new = microphone.dead.map { "No sound comes from \($0). Is the lid closed, or is it muted?" }
        guard (new == nil) != (deafness == nil) else { return }
        if let new { tell(new) } else { log("it hears again"); if note == deafness { note = nil } }
        deafness = new
        menuBar.isPaused = new != nil || microphone.isPaused
    }

    /// hasMore: Claude's screen shows more about it.
    func tell(_ text: String, hasMore: Bool = false) {
        log(text)
        (note, popup.hasMore) = (text, hasMore)
    }

    func log(_ text: String) { print(Date.now.formatted(date: .omitted, time: .standard), text) }
}
