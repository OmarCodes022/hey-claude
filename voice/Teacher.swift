import Accelerate
import Foundation

/// Teaches the end of the checker one voice, from the same few recordings as the small net. It takes some seconds.
enum Teacher {
    private static let own = (short: 1_500, long: 2_400), steps = 1_200, batch = 256, mine = 80, flat = Checker.ends.flat, hidden = Checker.ends.hidden
    private static let speed: Float = 1e-3, fade: Float = 0.02, kept: Float = 0.7

    /// isLong: they say "Hey Claude". Then "Claude" alone, from you or somebody else, must not be enough.
    static func teach(_ words: [[Float]], isLong: Bool = false) throws -> Data {
        guard let checker = Checker.everybody else { throw Learner.Problem.material }
        let others = try known(), talk = try Learner.talk()
        func findings(_ words: [[Float]], _ count: Int) -> [[Float]] {
            let variations = Variations(words: words, talk: talk, size: Checker.samples, ends: 0.99...1.3, speeds: (isLong ? 0.8 : 0.68)...1.22, fading: 40)
            var all = [[Float]](repeating: [], count: count)
            all.withUnsafeMutableBufferPointer { all in
                nonisolated(unsafe) let all = all
                DispatchQueue.concurrentPerform(iterations: count) { all[$0] = checker.findings(variations.next()) }
            }
            return all
        }
        // "Hey, Claude": many make a short pause there, but hardly while they record it.
        let voice = isLong ? findings(words + words.map(apart), own.long) : findings(words, own.short)
        let wrong = isLong ? findings(almost(words, talk), own.long) : []
        var end = Array(checker.weights.suffix(4)), pace = end.map { [Float](repeating: 0, count: $0.count) }, spread = pace
        for step in 0..<steps {
            var sounds: [Float] = [], answers: [Float] = []
            sounds.reserveCapacity(batch * flat)
            for index in 0..<batch {
                let isMine = index < mine, isWrong = isLong && index >= batch - mine, at = Int.random(in: 0..<others.count)
                sounds += isMine ? voice.randomElement()! : isWrong ? wrong.randomElement()! : others[at].findings
                answers.append(isMine || !isWrong && !isLong && others[at].isName ? 0.99 : 0.01)
            }
            let slopes = slopes(end, sounds, answers), rate = speed * (1 - Float(step) / Float(steps))
            for part in end.indices { adjust(&end[part], slopes[part], &pace[part], &spread[part], rate, step + 1) }
        }
        var new = checker
        new.weights.replaceSubrange(new.weights.count - 4..<new.weights.count, with: end)
        return new.data
    }

    /// What is close to "Hey Claude", made from it: only the end of it, and the end after other words.
    private static func almost(_ words: [[Float]], _ talk: [Float]) -> [[Float]] {
        words.flatMap { word -> [[Float]] in
            let end = Array(word[between(word)...]), level = Variations.level(end)
            return [end] + (0..<6).map { _ in
                let start = Int.random(in: 0..<talk.count - 8_000), before = Array(talk[start..<start + .random(in: 2_400...6_400)])
                return vDSP.multiply(level / max(1e-6, Variations.level(before)), before) + end
            }
        }
    }

    /// The same with a short pause between the two words.
    private static func apart(_ word: [Float]) -> [Float] {
        let at = between(word)
        return word[..<at] + [Float](repeating: 0, count: Int(Float.random(in: 0.05...0.35) * Float(WakeNet.rate))) + word[at...]
    }

    /// Whether it is two words: both are much louder than the moment between them.
    static func hasTwo(_ word: [Float]) -> Bool {
        guard word.count > 3_200 else { return false }
        func loudest(_ part: ArraySlice<Float>) -> Float { stride(from: part.startIndex, to: part.endIndex - 319, by: 160).map { vDSP.rootMeanSquare(part[$0..<$0 + 320]) }.max() ?? 0 }
        let at = between(word)
        return min(loudest(word[..<at]), loudest(word[at...])) > 2.5 * vDSP.rootMeanSquare(word[at..<at + 320])
    }

    /// Where the second word begins: before its K there is a moment without a sound.
    static func between(_ word: [Float]) -> Int {
        let step = 160, levels = stride(from: 0, to: word.count - 2 * step, by: step).map { vDSP.rootMeanSquare(word[$0..<$0 + 2 * step]) }
        let middle = levels.count / 5..<max(levels.count / 5 + 1, levels.count * 13 / 20)
        return middle.min { levels[$0] < levels[$1] }! * step
    }

    /// How each weight changes the mistakes. Every time, some of the findings are left out, so that it does not lean on a few.
    private static func slopes(_ end: [[Float]], _ sounds: [Float], _ answers: [Float]) -> [[Float]] {
        let sounds = vDSP.multiply(sounds, leftOut(sounds.count))
        var inner = Checker.multiply(sounds, turned(end[0], hidden, flat), batch, flat, hidden)
        var open = leftOut(inner.count)
        inner = vDSP.add(inner, (0..<batch).flatMap { _ in end[1] })
        open = vDSP.multiply(open, inner.map { $0 > 0 ? 1 : 0 })
        inner = vDSP.multiply(inner, open)
        let miss = zip(Checker.multiply(inner, end[2], batch, hidden, 1), answers).map { (1 / (1 + exp(-$0 - end[3][0])) - $1) / Float(batch) }
        let back = vDSP.multiply(Checker.multiply(miss, end[2], batch, 1, hidden), open), across = turned(back, batch, hidden)
        let each = (0..<hidden).map { vDSP.sum(across[$0 * batch..<($0 + 1) * batch]) }
        return [Checker.multiply(across, sounds, hidden, batch, flat), each, Checker.multiply(miss, inner, 1, batch, hidden), [vDSP.sum(miss)]]
    }

    /// Taken from anywhere in one long list, because dice are slow.
    private static func leftOut(_ count: Int) -> [Float] {
        let start = Int.random(in: 0..<dice.count - count)
        return Array(dice[start..<start + count])
    }
    private static let dice = (0..<1_000_000).map { _ in Float.random(in: 0..<1) < kept ? 1 / kept : 0 }

    private static func turned(_ matrix: [Float], _ rows: Int, _ columns: Int) -> [Float] {
        var output = [Float](repeating: 0, count: matrix.count)
        vDSP_mtrans(matrix, 1, &output, 1, vDSP_Length(columns), vDSP_Length(rows))
        return output
    }

    /// AdamW, like Trainer.
    private static func adjust(_ weights: inout [Float], _ slope: [Float], _ pace: inout [Float], _ spread: inout [Float], _ rate: Float, _ step: Int) {
        let first = 1 - pow(0.9, Float(step)), second = 1 - pow(0.999, Float(step))
        pace = vDSP.add(multiplication: (pace, 0.9), multiplication: (slope, 0.1))
        spread = vDSP.add(multiplication: (spread, 0.999), multiplication: (vDSP.square(slope), 0.001))
        let size = vDSP.add(1e-8, vForce.sqrt(vDSP.divide(spread, second)))
        weights = vDSP.add(multiplication: (weights, 1 - rate * fade), multiplication: (vDSP.divide(pace, size), -rate / first))
    }

    /// What the layers found in sounds of other people, and in sounds that are no words. Kept as 16 steps for each number.
    private static func known() throws -> [(isName: Bool, findings: [Float])] {
        let file = Learner.folder.appendingPathComponent("known.lzma")
        guard let all = try NSData(contentsOf: file).decompressed(using: .lzma) as Data?, all.count % (1 + flat / 2) == 0 else { throw Learner.Problem.material }
        let count = all.count / (1 + flat / 2)
        return (0..<count).map { index in
            let start = count + index * flat / 2
            return (all[index] == 1, all[start..<start + flat / 2].flatMap { [value($0 & 15), value($0 >> 4)] })
        }
    }
    private static func value(_ step: UInt8) -> Float { Float(step) * 0.4 - 2.4 }
}
