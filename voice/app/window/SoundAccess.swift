import Foundation

/// The sound of other apps: how it tells a video or its own voice from you, so it cannot work without it.
/// There is no public way to ask macOS whether that is allowed, and without it there is only silence. This one is private, but it answers at once and
/// asks nobody. Should it be gone one day, or no longer know this permission, then a sound that really came in counts more than what it says.
enum SoundAccess {
    private typealias Look = @convention(c) (CFString, CFDictionary?) -> Int
    private static let look: Look? = dlsym(dlopen("/System/Library/PrivateFrameworks/TCC.framework/Versions/A/TCC", RTLD_NOW), "TCCAccessPreflight").map { unsafeBitCast($0, to: Look.self) }

    /// 0: allowed, 1: refused, 2: not asked yet. Nothing when macOS does not say.
    private static var answer: Int? { look?("kTCCServiceAudioCapture" as CFString, nil) }
    /// Sound came in although macOS had not said yes, so its answer is worth nothing on this Mac.
    nonisolated(unsafe) private static var isWrong = false
    /// As this running app sees it.
    static var own: Permit.State { isWrong || answer == 0 ? .on : answer == 1 ? .off : .notAsked }
    /// See MacAccess.look.
    static var state: Permit.State {
        guard !isWrong, let seen = MacAccess.seen else { return own }
        return [Permit.State.on, .off].first { seen.contains("sound-\($0)") } ?? .notAsked
    }
    static func heardSomething() { if answer != 0 { isWrong = true } }

    /// macOS asks while the app listens to itself for a moment. When there is no question left to ask, it plays a sound, to hear whether it comes back.
    static func ask() {
        Playback.ask { heardSomething() }
        if answer != 2 { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { Chime.play() } }
    }
}
