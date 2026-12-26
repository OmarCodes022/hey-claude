import Foundation

/// Learns, pitch by pitch, how something that is played sounds once it has gone through a speaker and the room, and takes
/// that out of what the microphone hears. It follows changes in a few seconds. (Recursive least squares.)
struct EchoFilter {
    static let bands = 3..<240, taps = 30  // 0.24 seconds of room
    private static let memory: Float = 0.998, start: Float = 100
    private let count = bands.count, square = taps * taps
    private var played: (re: [Float], im: [Float]), room: (re: [Float], im: [Float]), sure: (re: [Float], im: [Float])
    private var frames = 0

    init() {
        let few = [Float](repeating: 0, count: Self.bands.count * Self.taps), many = [Float](repeating: 0, count: Self.bands.count * Self.taps * Self.taps)
        (played, room, sure) = ((few, few), (few, few), (many, many))
        for band in 0..<count { for tap in 0..<Self.taps { sure.re[band * square + tap * Self.taps + tap] = Self.start } }
    }

    /// The next moment of what was played goes in, and is taken out of the same moment of what was heard.
    mutating func clean(_ heard: inout Spectrum, played new: Spectrum?) {
        let taps = Self.taps, square = square
        frames += 1
        let settles = frames % 50 == 0
        var px = [Float](repeating: 0, count: taps), py = px
        played.re.withUnsafeMutableBufferPointer { xr in played.im.withUnsafeMutableBufferPointer { xi in
        room.re.withUnsafeMutableBufferPointer { hr in room.im.withUnsafeMutableBufferPointer { hi in
        sure.re.withUnsafeMutableBufferPointer { pr in sure.im.withUnsafeMutableBufferPointer { pi in
        px.withUnsafeMutableBufferPointer { px in py.withUnsafeMutableBufferPointer { py in
            for band in 0..<count {
                let xr = xr.baseAddress! + band * taps, xi = xi.baseAddress! + band * taps, hr = hr.baseAddress! + band * taps, hi = hi.baseAddress! + band * taps
                let pr = pr.baseAddress! + band * square, pi = pi.baseAddress! + band * square, at = band + Self.bands.lowerBound
                memmove(xr + 1, xr, (taps - 1) * 4)
                memmove(xi + 1, xi, (taps - 1) * 4)
                (xr[0], xi[0]) = (new?.re[at] ?? 0, new?.im[at] ?? 0)
                var power: Float = 0, er = heard.re[at], ei = heard.im[at]
                for tap in 0..<taps {
                    power += xr[tap] * xr[tap] + xi[tap] * xi[tap]
                    er -= hr[tap] * xr[tap] + hi[tap] * xi[tap]
                    ei -= hr[tap] * xi[tap] - hi[tap] * xr[tap]
                }
                (heard.re[at], heard.im[at]) = (er, ei)
                guard power > 1e-7 else { continue }  // nothing to learn from silence
                var total = Self.memory + 1e-6
                for row in 0..<taps {
                    let a = pr + row * taps, b = pi + row * taps
                    var re: Float = 0, im: Float = 0
                    for tap in 0..<taps { re += a[tap] * xr[tap] - b[tap] * xi[tap]; im += a[tap] * xi[tap] + b[tap] * xr[tap] }
                    (px[row], py[row]) = (re, im)
                    total += xr[row] * re + xi[row] * im
                }
                let part = 1 / total, fade = 1 / Self.memory
                for row in 0..<taps {
                    let gr = px[row] * part, gi = py[row] * part, a = pr + row * taps, b = pi + row * taps
                    hr[row] += gr * er + gi * ei
                    hi[row] += gi * er - gr * ei
                    for tap in 0..<taps {
                        a[tap] = (a[tap] - gr * px[tap] - gi * py[tap]) * fade
                        b[tap] = (b[tap] - gi * px[tap] + gr * py[tap]) * fade
                    }
                }
                if settles { Self.settle(pr, pi) }
            }
        } } } } } } } }
    }

    /// Small errors would add up.
    private static func settle(_ re: UnsafeMutablePointer<Float>, _ im: UnsafeMutablePointer<Float>) {
        for row in 0..<taps {
            for tap in 0..<row {
                let a = row * taps + tap, b = tap * taps + row, real = (re[a] + re[b]) / 2, other = (im[a] - im[b]) / 2
                (re[a], re[b], im[a], im[b]) = (real, real, other, -other)
            }
            (re[row * taps + row], im[row * taps + row]) = (min(re[row * taps + row], 10_000), 0)
        }
    }
}
