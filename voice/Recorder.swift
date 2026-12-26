import Accelerate
import Foundation

/// Finds the name in the sound of the microphone, while you say it ten times. It listens for the name itself, and not for something loud
/// between two silences: a video, music or an echo in the room would never let that end. (Numbers: CHANGELOG.md, 26 December.)
final class Recorder {
    enum Answer: Equatable { case good, tooLong, tooShort, other }
    private static let step = 320, look = 1_280, rate = Int(WakeNet.rate)  // 0.02 and 0.08 seconds
    /// Both know the name from many people, but not this voice yet. So a little of both is enough, and only both together.
    private static let asks: Float = 0.2, agrees: Float = 0.1
    private static let kept = 5 * rate, between = 0.75

    private let likeness: ([Float]) -> Float  // how much the last 1.5 seconds end with the name, from 0 to 1
    private let isLong: Bool  // "Hey Claude"
    private let answer: (Answer, [Float]) -> Void
    private var sound: [Float] = [], heard = 0, looked = 0  // all of it so far, in samples
    private var best: (score: Float, at: Int)?, foundAt = -10 * rate
    private var talk = Talk()

    /// net and checker: the ones for everybody.
    convenience init(net: WakeNet?, checker: Checker? = .everybody, isLong: Bool = false, answer: @escaping (Answer, [Float]) -> Void) {
        self.init(isLong: isLong, likeness: { sound in
            guard let score = net?.score(Array(sound.suffix(WakeNet.samples))), score > Self.asks else { return 0 }
            return checker.map { $0.score(sound) > Self.agrees } ?? true ? score : 0
        }, answer: answer)
    }
    init(isLong: Bool = false, likeness: @escaping ([Float]) -> Float, answer: @escaping (Answer, [Float]) -> Void) {
        (self.isLong, self.likeness, self.answer) = (isLong, likeness, answer)
        sound = [Float](repeating: 0, count: Checker.samples)
    }

    func hear(_ new: [Float]) {
        for start in stride(from: 0, to: new.count, by: Self.step) { hear(piece: new[start..<min(new.count, start + Self.step)]) }
    }

    private func hear(piece: ArraySlice<Float>) {
        sound += piece
        heard += piece.count
        if sound.count > Self.kept + Self.rate { sound.removeFirst(sound.count - Self.kept) }
        if let ended = talk.hear(max(1e-6, vDSP.rootMeanSquare(piece))), best == nil, Double(heard - foundAt) / Double(Self.rate) > 1.5 { answer(ended, []) }
        guard heard - looked >= Self.look else { return }
        looked = heard
        find()
    }

    private func find() {
        let score = likeness(Array(sound.suffix(Checker.samples)))
        if score > 0, Double(heard - foundAt) > Self.between * Double(Self.rate), score > best?.score ?? 0 { best = (score, heard) }
        // A moment later its end is there too.
        guard let best, heard - best.at >= 3 * Self.look else { return }
        (self.best, foundAt) = (nil, best.at)
        let word = cut()
        answer(word.count < Self.rate / 6 ? .tooShort : !isLong || Teacher.hasTwo(word) ? .good : .other, word)
    }

    /// Only the word: from its loudest moment to both sides, until it is nearly as quiet as what was there before it.
    private func cut() -> [Float] {
        let levels = stride(from: 0, to: sound.count - Self.step + 1, by: Self.step).map { vDSP.rootMeanSquare(sound[$0..<$0 + Self.step]) }
        let longest = isLong ? 75 : 55, gap = isLong ? 15 : 6, recent = max(0, levels.count - longest - 14)..<levels.count
        let before = levels[..<recent.lowerBound].filter { $0 > 0 }.sorted(), around = levels[recent].sorted()
        let room = max(before.isEmpty ? 0 : before[before.count / 2], around[around.count / 4])  // it can have become loud just now
        guard let top = recent.max(by: { levels[$0] < levels[$1] }) else { return [] }
        let limit = max(room * 1.6, levels[top] * 0.07)
        func edge(_ way: Int) -> Int {
            var last = top, at = top + way
            while recent.contains(at), abs(at - last) <= gap { if levels[at] > limit { last = at }; at += way }
            return last
        }
        let end = edge(1), start = max(edge(-1), end - longest)
        return Array(sound[max(0, start * Self.step - Self.rate / 20)..<min(sound.count, (end + 1) * Self.step + Self.rate / 20)])
    }

    /// Notices that somebody said something, only to tell what was wrong with it.
    private struct Talk {
        private var levels: [Float] = [], length = 0, quiet = 0, loudest: Float = 0
        mutating func hear(_ level: Float) -> Answer? {
            levels = levels.suffix(149) + [level]
            let room = levels.sorted()[levels.count / 5]
            guard length > 0 else { if levels.count > 15, level > room * 5 { (length, loudest, quiet) = (1, level, 0) }; return nil }
            (length, loudest) = (length + 1, max(loudest, level))
            quiet = level < max(room * 2, loudest * 0.08) ? quiet + 1 : 0
            guard quiet == 15 || length > 150 else { return nil }
            defer { length = 0 }
            return length - quiet < 9 ? .tooShort : length - quiet > 70 ? .tooLong : .other
        }
    }
}
