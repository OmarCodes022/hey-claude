import AppKit

/// What it cannot work without can be turned off in System Settings at any time. Then it says so, once, with a button that goes there.
extension Controller {
    func checkAccess() {
        Task {
            await MacAccess.look()
            found()
        }
    }

    private func found() {
        let sound = Permit.sound.state
        // What began while macOS did not allow it is silent for good.
        if sound == .on, lacksSound { [microphone.playback, microphone.music, callSound].forEach { $0.beginAgain() } }
        lacksSound = sound != .on
        guard settings.isSetUp else { return }  // the setup says it on its pages
        let new: Permit? = sound == .off ? .sound : settings.hasFullAccess && Permit.apps.state == .off ? .apps : nil
        guard new != lacks else { return }
        if let lacks, note == Self.lacking(lacks) { note = nil }
        // Never over something else. The next look says it then.
        guard new == nil || note == nil && !flow.isOpen && !job.isOpen && askedAt == nil && session.state.talk != .speaking && !listener.isSpeaking else { return lacks = nil }
        lacks = new
        if let new { tell(Phrase(key: Self.lacking(new)), more: .open) }
    }

    static func lacking(_ permit: Permit) -> String {
        permit == .sound ? "It is not allowed to hear other apps, so a video or its own voice can call it. Turn that on" : "It is not allowed to use your apps. Turn that on, so that Claude can click and type"
    }

    func openLacking() {
        guard let lacks else { return }
        note = nil
        Task { await lacks.ask() }
        lookOften()
    }

    /// Somebody is on the way to a switch, so it should count soon after.
    func lookOften() {
        Task { for _ in 0..<24 { try? await Task.sleep(for: .seconds(5)); await MacAccess.look(); found() } }
    }
}
