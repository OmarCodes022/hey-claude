import Foundation

/// Listens for the name under music or a video, in the sound without them. It decides like Ear, with the same rules.
/// Over music as loud as the voice, "Claude" is heard 91 times of 100 instead of 52 (computer voices).
struct Under {
    private static let isItself: Float = 0.9  // how much the song itself may sound like the name
    private var ear: Ear
    var opinion: Float { ear.opinion }

    init(_ checker: Checker?) { ear = Ear(checker) }

    /// left: what the microphone heard, without the music.
    mutating func hear(_ left: [Float]) { ear.hear(left) }

    mutating func isName(_ music: Playback, net: WakeNet, sure: Float, certain: Float, isLong: Bool) -> Bool {
        guard let checker = ear.checker, music.echo.isSettled, !music.echo.isResting else { ear.rest(); return false }
        let score = net.score(Array(ear.sound.suffix(WakeNet.samples)))
        guard ear.isName(score, by: net.shape, sure: sure, certain: certain, isLong: isLong) else { return false }
        return !music.says { checker.score($0) > Self.isItself }
    }
}
