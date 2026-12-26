import Foundation

/// Takes Claude's own voice out of what the microphone hears, so that you can be heard under it. It knows what is played, and
/// finds out by itself how much later and how changed that comes back.
final class EchoRemover {
    private static let late = 450, span = 600  // the most that a speaker can be late, and what is compared to find it, in steps of 0.008 seconds
    private static let ahead = 5, patience = 12  // steps
    private var filter = EchoFilter(), wide = EchoFilter()  // for what both sides share, and for how they differ
    private let lock = NSLock()
    private var played: [Float] = [], apart: [Float] = [], heard: [Float] = []  // not split yet
    private var spectra: [Spectrum] = [], sides: [Spectrum] = [], first = 0  // of what was played, and the number of the first
    private var loudPlayed: [SIMD4<Float>] = [], loudHeard: [SIMD4<Float>] = []
    private var waiting: [Spectrum] = []
    private var number = 0  // of the next moment that was heard
    private var given = (played: 0, heard: 0)
    private var delay: Int?, maybe: Int?
    private var tail = [Float](repeating: 0, count: Spectrum.size)
    /// It knows how late the speaker is, and works.
    var isReady: Bool { delay != nil }
    /// It has learned the room too. In the first two seconds it adds more than it takes away.
    var isSettled: Bool { learned > 250 }
    private var learned = 0
    /// What is played cannot be heard right now, because the app keeps it silent. So there is nothing to take out, and nothing to learn.
    var isResting = false

    func reset() {
        lock.lock()
        defer { lock.unlock() }
        clear()
    }

    private func clear() {
        (filter, wide, apart, sides) = (EchoFilter(), EchoFilter(), [], [])
        (played, heard, spectra, first, loudPlayed, loudHeard, waiting, number, given) = ([], [], [], 0, [], [], [], 0, (0, 0))
        (delay, maybe, tail, learned) = (nil, nil, [Float](repeating: 0, count: Spectrum.size), 0)
    }

    /// side: half of the difference between left and right, for speakers that play both. All of it in one go, or never.
    func play(_ sound: UnsafeBufferPointer<Float>, side: [Float]? = nil) {
        lock.lock()
        defer { lock.unlock() }
        given.played += sound.count
        played += sound
        Self.split(&played) { spectra.append($0); loudPlayed.append($0.loudness) }
        if let side { apart += side; Self.split(&apart) { sides.append($0) } }
        let old = spectra.count - Self.late - Self.span - 100
        if old > 200 { spectra.removeFirst(old); sides.removeFirst(min(old, sides.count)); loudPlayed.removeFirst(old); first += old }
    }

    /// Gives back what is left of it, a few hundredths of a second later.
    func hear(_ sound: UnsafeBufferPointer<Float>) -> [Float] {
        lock.lock()
        defer { lock.unlock() }
        if given.played == 0 { return Array(sound) }
        given.heard += sound.count
        if abs(given.played - given.heard) > 16_000 { clear(); return Array(sound) }  // one of them had a break
        heard += sound
        Self.split(&heard) { waiting.append($0) }
        var output: [Float] = []
        while let next = waiting.first {
            let wanted = number - (delay ?? 0) + Self.ahead - first
            if wanted >= spectra.count, waiting.count < Self.patience { break }
            waiting.removeFirst()
            output += clean(next, with: spectra.indices.contains(wanted) ? spectra[wanted] : nil, side: sides.indices.contains(wanted) ? sides[wanted] : nil)
        }
        return output
    }

    private func clean(_ moment: Spectrum, with played: Spectrum?, side: Spectrum?) -> [Float] {
        var moment = moment
        loudHeard.append(moment.loudness)
        if loudHeard.count >= 2 * Self.span { loudHeard.removeFirst(loudHeard.count - Self.span) }  // not each time, because that copies all of it
        number += 1
        if !isResting {
            if number % 125 == 0 { findDelay() }
            if delay != nil {
                filter.clean(&moment, played: played)
                if !sides.isEmpty { wide.clean(&moment, played: side) }
                learned += 1
            }
        }
        let sound = moment.sound()
        for index in 0..<Spectrum.size { tail[index] += sound[index] }
        defer { tail = Array(tail.dropFirst(Spectrum.step)) + [Float](repeating: 0, count: Spectrum.step) }
        return Array(tail.prefix(Spectrum.step))
    }

    /// Where the loud and quiet moments of both fit best. Twice the same, or a single wrong guess would make it learn again.
    private func findDelay() {
        guard loudHeard.count >= Self.span else { return }
        let mine = Self.shape(loudHeard.suffix(Self.span)), end = number - first
        var best: (Float, Int) = (0.5, -1)
        for late in 0..<Self.late {
            let last = end - late
            guard last <= loudPlayed.count, last >= Self.span else { continue }
            let theirs = Self.shape(loudPlayed[last - Self.span..<last])
            let fit = zip(mine.values, theirs.values).reduce(Float(0)) { $0 + ($1.0 * $1.1).sum() } / sqrt(mine.size * theirs.size + 1e-9)
            if fit > best.0 { best = (fit, late) }
        }
        guard best.1 >= 0, delay.map({ abs($0 - best.1) > 4 }) ?? true else { return maybe = nil }
        guard let maybe, abs(maybe - best.1) <= 2 else { return maybe = best.1 }
        (delay, self.maybe, filter, wide, learned) = (best.1, nil, EchoFilter(), EchoFilter(), 0)
    }

    private static func shape(_ loud: ArraySlice<SIMD4<Float>>) -> (values: [SIMD4<Float>], size: Float) {
        let mean = loud.reduce(SIMD4<Float>(), +) / Float(loud.count), values = loud.map { $0 - mean }
        return (values, values.reduce(0) { $0 + ($1 * $1).sum() })
    }

    private static func split(_ sound: inout [Float], _ use: (Spectrum) -> Void) {
        var start = 0
        while start + Spectrum.size <= sound.count { use(Spectrum(sound[start..<start + Spectrum.size])); start += Spectrum.step }
        sound.removeFirst(start)
    }
}
