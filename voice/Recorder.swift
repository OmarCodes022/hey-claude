import Accelerate
import Foundation

/// Finds single words in the sound of the microphone, while you say the name ten times.
final class Recorder {
    enum Answer: Equatable { case good, tooLong, tooShort, other }
    private static let step = 320, rate = Int(WakeNet.rate)  // 0.02 seconds
    private let net: WakeNet?
    private let isLong: Bool  // "Hey Claude"
    private let answer: (Answer, [Float]) -> Void
    private var sound: [Float] = [], levels: [Float] = []
    private var start: Int?, loudest: Float = 0, quiet = 0

    /// net: the one for everybody. It does not know this voice, but hears whether it could be the name.
    init(net: WakeNet?, isLong: Bool = false, answer: @escaping (Answer, [Float]) -> Void) { (self.net, self.isLong, self.answer) = (net, isLong, answer) }

    func hear(_ new: [Float]) {
        sound += new
        while sound.count >= (levels.count + 1) * Self.step {
            let from = levels.count * Self.step
            levels.append(max(1e-6, vDSP.rootMeanSquare(sound[from..<from + Self.step])))
            look()
        }
        if start == nil, levels.count > 500 {  // keeps the last five seconds
            levels.removeFirst(250)
            sound.removeFirst(250 * Self.step)
        }
    }

    private func look() {
        let level = levels.last!, at = levels.count - 1
        let room = levels.suffix(150).min()!
        guard let start else {
            if levels.count > 15, level > room * 5 { (self.start, loudest, quiet) = (at, level, 0) }
            return
        }
        loudest = max(loudest, level)
        quiet = level < max(room * 3, loudest * 0.06) ? quiet + 1 : 0
        guard quiet == 15 || at - start > 120 else { return }  // 0.3 seconds of silence, or it goes on and on
        let end = at - quiet
        self.start = nil
        judge(start, end)
        (sound, levels) = (Array(sound.suffix(20 * Self.step + sound.count % Self.step)), Array(levels.suffix(20)))
    }

    private func judge(_ start: Int, _ end: Int) {
        let seconds = Double(end - start + 1) * 0.02
        let word = Array(sound[max(0, start * Self.step - Self.rate * 5 / 100)..<min(sound.count, (end + 1) * Self.step + Self.rate / 20)])
        answer(seconds < (isLong ? 0.36 : 0.16) ? .tooShort : seconds > (isLong ? 1.45 : 1.1) ? .tooLong : couldBeName(word) && (!isLong || Teacher.hasTwo(word)) ? .good : .other, word)
    }

    /// Real names pass this, and what is far from them does not. Close words do, so it is only a first look.
    private func couldBeName(_ word: [Float]) -> Bool {
        guard let net else { return true }
        let framed = [Float](repeating: 0, count: WakeNet.samples) + word + [Float](repeating: 0, count: WakeNet.samples / 2)
        let faint = vDSP.maximumMagnitude(word) * 0.003
        let room = framed.map { $0 + .random(in: -faint...faint) }
        return stride(from: 0, through: room.count - WakeNet.samples, by: 1_280).contains { net.score(Array(room[$0..<$0 + WakeNet.samples])) > 0.2 }
    }
}
