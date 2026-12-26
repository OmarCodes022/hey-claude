import Accelerate
import Foundation

/// Listens a second time, and better, when the small net believes that it heard the name. It looks at the last 1.5 seconds.
///
/// The layers are those of Google's speech embedding (Apache 2.0), which learned from very many people how speech sounds. They
/// were trained further on the name, and on sounds that are none: sighs, snoring, coughs, doors, other words.
struct Checker {
    static let frames = 148, bands = 32, samples = frames * 160 + 240
    private static let loud: Float = 1_500  // every sound is made that loud first

    /// One layer looks at 3 neighbours in time, in pitch, or in both. After some of them only the largest of 2 stays.
    private struct Layer { let from: Int, to: Int, high: Int, wide: Int, halves: (high: Bool, wide: Bool) }
    private static let layers: [Layer] = {
        let sizes = [1] + [Int](repeating: 24, count: 3) + [Int](repeating: 48, count: 4) + [Int](repeating: 72, count: 4) + [Int](repeating: 96, count: 9)
        let both = [2, 10, 18], onlyWide = [6, 14]
        return (0..<20).map { at in
            let isWide = at == 0 || at % 2 == 1 && at < 19
            return Layer(from: sizes[at], to: sizes[at + 1], high: at == 0 || !isWide ? 3 : 1, wide: isWide ? 3 : 1,
                         halves: (both.contains(at), both.contains(at) || onlyWide.contains(at)))
        }
    }()
    static let ends = (flat: 960, hidden: 64)
    /// How sure it has to be of the longer name. Measured with 36 voices, most of them with an accent.
    static let certainLong: Float = 0.8
    /// Two words are harder to hear under music, and while Claude talks. There it may be a bit less sure, measured with eight voices.
    static let certainLongUnder: Float = 0.7, certainLongOver: Float = 0.65
    static let sizes = layers.flatMap { [$0.to * $0.from * $0.high * $0.wide, $0.to] } + [ends.flat, ends.flat, ends.flat * ends.hidden, ends.hidden, ends.hidden, 1]

    /// Two for each layer, a scale and a shift that make its findings even, and then the end, which decides.
    var weights: [[Float]]

    static var everybody: Checker? { Checker(at: Learner.folder.appendingPathComponent("checker.bin")) }
    /// own: the one that learned the voice of this user.
    static func load(own: URL) -> Checker? { Checker(at: own) ?? everybody }
    private init?(at file: URL) {
        guard let data = try? Data(contentsOf: file) else { return nil }
        self.init(data)
    }
    var data: Data { weights.reduce(into: Data()) { all, some in some.withUnsafeBytes { all.append(contentsOf: $0) } } }

    init?(_ data: Data) {
        guard data.count == Self.sizes.reduce(0, +) * 4 else { return nil }
        let floats = data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        var start = 0
        weights = Self.sizes.map { size in
            defer { start += size }
            return Array(floats[start..<start + size])
        }
        // A damaged file would make it deaf. Then the one for everybody is better.
        guard floats.allSatisfy(\.isFinite), weights.allSatisfy({ $0.contains { $0 != 0 } }) else { return nil }
    }

    /// How sure it is that the sound ends with the name, from 0 to 1.
    func score(_ sound: [Float]) -> Float {
        let inner = vDSP.add(Self.multiply(weights[42], findings(sound), Self.ends.hidden, Self.ends.flat, 1), weights[43]).map { max(0, $0) }
        return 1 / (1 + exp(-vDSP.dot(inner, weights[44]) - weights[45][0]))
    }

    /// What the layers make of the sound. It is the same for every user, only the end learns a voice.
    func findings(_ sound: [Float]) -> [Float] {
        var value = Self.spectrum(sound), height = Self.frames, width = Self.bands
        for (at, layer) in Self.layers.enumerated() {
            value = Self.convolve(value, &height, width, layer, weights[at * 2], weights[at * 2 + 1])
            if at < Self.layers.count - 1 { value = value.map { max($0 < 0 ? $0 * 0.2 : $0, -0.4) } }
            value = Self.halve(value, &height, &width, layer)
        }
        return vDSP.add(vDSP.multiply(value, weights[40]), weights[41])
    }

    /// All neighbours of all places as one large matrix. The processor multiplies such a one in no time.
    private static func convolve(_ input: [Float], _ height: inout Int, _ width: Int, _ layer: Layer, _ weights: [Float], _ bias: [Float]) -> [Float] {
        let new = height - layer.high + 1, places = new * width, side = layer.wide / 2
        var around = [Float](repeating: 0, count: layer.from * layer.high * layer.wide * places)
        input.withUnsafeBufferPointer { input in
            around.withUnsafeMutableBufferPointer { around in
                var line = around.baseAddress!
                for source in 0..<layer.from {
                    for down in 0..<layer.high {
                        for across in 0..<layer.wide {
                            let move = across - side, first = max(0, -move), last = min(width, width - move)
                            for row in 0..<new {
                                (line + row * width + first).update(from: input.baseAddress! + (source * height + row + down) * width + first + move, count: last - first)
                            }
                            line += places
                        }
                    }
                }
            }
        }
        var output = multiply(weights, around, layer.to, layer.from * layer.high * layer.wide, places)
        output.withUnsafeMutableBufferPointer { output in
            for channel in 0..<layer.to {
                let line = output.baseAddress! + channel * places
                var more = bias[channel]
                vDSP_vsadd(line, 1, &more, line, 1, vDSP_Length(places))
            }
        }
        height = new
        return output
    }

    private static func halve(_ input: [Float], _ height: inout Int, _ width: inout Int, _ layer: Layer) -> [Float] {
        guard layer.halves.wide else { return input }
        let (oldHeight, oldWidth, down) = (height, width, layer.halves.high ? 2 : 1)
        (height, width) = (height / down, width / 2)
        var output = [Float](repeating: 0, count: layer.to * height * width), at = 0
        for channel in 0..<layer.to {
            for row in 0..<height {
                for column in 0..<width {
                    let start = (channel * oldHeight + row * down) * oldWidth + column * 2
                    var most = max(input[start], input[start + 1])
                    if down == 2 { most = max(most, input[start + oldWidth], input[start + oldWidth + 1]) }
                    output[at] = most
                    at += 1
                }
            }
        }
        return output
    }

    static func multiply(_ a: [Float], _ b: [Float], _ rows: Int, _ inner: Int, _ columns: Int) -> [Float] {
        var output = [Float](repeating: 0, count: rows * columns)
        vDSP_mmul(a, 1, b, 1, &output, 1, vDSP_Length(rows), vDSP_Length(columns), vDSP_Length(inner))
        return output
    }

    /// 32 pitches from 60 to 3800 hertz, on the scale the embedding was made with: even up to 1000 hertz, then always the same step up.
    private static let filters: [(first: Int, weights: [Float])] = {
        let step = log(6.4) / 27, top = 15 + log(3.8) / step
        let edges = (0...bands + 1).map { index -> Double in
            let at = 0.9 + (top - 0.9) * Double(index) / Double(bands + 1)
            return (at < 15 ? at * 200 / 3 : 1_000 * exp((at - 15) * step)) / WakeNet.rate * 512
        }
        return (0..<bands).map { band in
            let (low, middle, high) = (edges[band], edges[band + 1], edges[band + 2]), first = Int(low)
            let size = 2 / (high - low) / WakeNet.rate * 512
            return (first, (first...Int(high) + 1).map { Float(max(0, min((Double($0) - low) / (middle - low), (high - Double($0)) / (high - middle))) * size) })
        }
    }()

    private static func spectrum(_ sound: [Float]) -> [Float] {
        let level = loud / Variations.level(sound) / 2  // the half, because vDSP gives twice as much
        return WakeNet.spectrum(vDSP.multiply(level, sound), frames: frames, filters).map { max(-4, $0 / log(10) + 2) }
    }
}
