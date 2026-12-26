import Foundation

/// The same decision while Claude talks. Its voice is taken out of the sound first, and the sound as it is counts too. Claude's own
/// words can be like its name, but then they are so in its clean sound as well.
///
/// Measured with its real voice from a speaker, and names down to a sixteenth as loud: one rule for every voice, and no net that is
/// trained for this by hand. Coughs and sighs stopped it 26 times in 16 minutes before, and 3 times with it.
struct EarOver {
    private static let asks: Float = 0.3, looks = 3  // in a row. With 2, a third more other words stopped it
    private static let late = 20  // looks, 1.6 seconds: a wireless speaker plays that much later at most
    private static let isItself: Float = 0.9
    private var hits = [0, 0], opinions: [[Float]] = [[], []]
    private var itself: [Float] = []  // how much Claude's own sound was like its name, lately

    /// heard: the last 1.5 seconds, as they are and without its voice, once that can be done. own: what Claude said in them.
    mutating func isName(_ heard: [[Float]], own: [Float]?, net: WakeNet, checker: Checker, certain: Float) -> Bool {
        itself = itself.suffix(Self.late - 1) + [own.map(checker.score) ?? 0]
        var isName = false
        for (at, sound) in heard.enumerated() {
            hits[at] = net.score(Array(sound.suffix(WakeNet.samples))) > Self.asks ? hits[at] + 1 : 0
            opinions[at] = hits[at] > 0 ? opinions[at].suffix(Self.looks - 1) + [checker.score(sound)] : []
            if hits[at] >= Self.looks, opinions[at].reduce(0, +) / Float(Self.looks) > certain { isName = true }
        }
        return isName && itself.max()! < Self.isItself
    }
}
