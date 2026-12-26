import Foundation

/// Decides whether the name was said. A small net is always on, and rather believes it too often. Only then the checker looks at
/// the same moment, and both have to agree. So sighs and snoring wake nobody, and a quiet name still does.
struct Ear {
    static let samples = Checker.samples
    /// Over this, the small net asks the checker. It only learned "Claude", so for "Hey Claude" it is less sure.
    private static let asks: (short: Float, long: Float) = (0.5, 0.3)
    private static let looks = (alone: 3, checked: 2)  // in a row, because a single one can be wrong

    let checker: Checker?  // without it the small net decides alone
    private(set) var sound = [Float](repeating: 0, count: samples)
    private var hits = 0
    private var opinions: [Float] = []
    private var alone = 0  // looks in which the small net would have been sure enough by itself
    /// How sure the checker was when it refused what the small net alone would have taken for the name.
    var refused: Float?

    init(_ checker: Checker?) { self.checker = checker }

    /// Everything the microphone hears, to look back 1.5 seconds.
    mutating func hear(_ new: some Collection<Float>) {
        sound += new
        sound.removeFirst(sound.count - Self.samples)
    }

    /// score: what a net of this shape makes of the last second. sure: how sure it would have to be alone. certain: the same for the
    /// checker. Call it at every look, and it stays true for as long as it hears the name.
    mutating func isName(_ score: Float, by shape: WakeNet.Shape, sure: Float, certain: Float, isLong: Bool = false) -> Bool {
        hits = score > (checker == nil ? sure : sure * (isLong ? Self.asks.long : Self.asks.short) / shape.sure) ? hits + 1 : 0
        guard let checker else { return hits >= Self.looks.alone }
        opinions = hits > 0 ? opinions.suffix(1) + [checker.score(sound)] : []
        alone = score > sure ? alone + 1 : 0
        let isName = hits >= Self.looks.checked && opinions.reduce(0, +) / 2 > certain
        refused = !isName && alone == Self.looks.alone ? opinions.reduce(0, +) / 2 : nil
        return isName
    }

    /// How sure the checker was lately.
    var opinion: Float { opinions.isEmpty ? 0 : opinions.reduce(0, +) / Float(opinions.count) }
    /// How sure both are, to show it.
    func shown(_ score: Float) -> Float { min(score, opinions.last ?? score) }

    mutating func forget() { self = Ear(checker) }
    /// Somebody else decides for now. It goes on hearing, but what it believed before does not count any more.
    mutating func rest() { (hits, opinions, alone, refused) = (0, [], 0, nil) }
}
