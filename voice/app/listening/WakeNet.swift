import Accelerate
import Foundation

/// A tiny network that knows the sound of one word. It looks at the last second of sound.
/// The input is made independent of loudness, so a whisper looks the same as a shout.
struct WakeNet {
    static let rate = 16_000.0, samples = 15_600, frames = 96, bands = 40
    /// The small one was made for a single voice. The big one learned from many, and then the voice of its user.
    struct Shape {
        let channels: [Int], hidden: Int
        /// How sure it has to be, as it was measured.
        let sure: Float
        /// The same for the checker behind it.
        let certain: Float
        /// Surer while everybody sleeps: a noise in the room must not wake them.
        let certainAtNight: Float
        /// And while Claude talks.
        let certainOver: Float
        static let small = Shape(channels: [1, 24, 32, 48], hidden: 48, sure: 0.75, certain: 0.7, certainAtNight: 0.85, certainOver: 0.85), big = Shape(channels: [1, 32, 64, 96], hidden: 96, sure: 0.9, certain: 0.95, certainAtNight: 0.95, certainOver: 0.97)
        /// Sizes of the weights, in the order they are stored.
        var sizes: [Int] {
            var all: [Int] = []
            for layer in 1..<channels.count { all += [channels[layer] * channels[layer - 1] * 9, channels[layer]] }
            return all + [hidden * channels.last! * 12 * 5, hidden, hidden, 1]
        }
    }

    let shape: Shape
    let weights: [[Float]]

    init?(_ data: Data) {
        let floats = data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        guard let shape = [Shape.small, .big].first(where: { $0.sizes.reduce(0, +) == floats.count }) else { return nil }
        var start = 0
        self.shape = shape
        weights = shape.sizes.map { size in
            defer { start += size }
            return Array(floats[start..<start + size])
        }
    }

    /// How sure it is that the word was just said, from 0 to 1.
    func score(_ sound: [Float]) -> Float {
        var input = Self.features(sound), height = Self.frames, width = Self.bands
        for layer in 1..<shape.channels.count {
            input = Self.convolve(input, height, width, shape.channels[layer - 1], shape.channels[layer],
                                  weights[layer * 2 - 2], weights[layer * 2 - 1])
            height /= 2
            width /= 2
        }
        let inner = Self.dense(input, weights[6], weights[7]).map { max(0, $0) }
        return 1 / (1 + exp(-Self.dense(inner, weights[8], weights[9])[0]))
    }

    private static func dense(_ input: [Float], _ weights: [Float], _ bias: [Float]) -> [Float] {
        weights.withUnsafeBufferPointer { all in
            bias.indices.map { row in
                var sum: Float = 0
                vDSP_dotpr(input, 1, all.baseAddress! + row * input.count, 1, &sum, vDSP_Length(input.count))
                return sum + bias[row]
            }
        }
    }

    /// 3x3, every second position, then only what is positive. First the nine values around each position stand below each other, for
    /// all channels, and then it is one multiplication, which the Mac does many times faster than one by one.
    private static func convolve(_ input: [Float], _ height: Int, _ width: Int, _ from: Int, _ to: Int,
                                 _ weights: [Float], _ bias: [Float]) -> [Float] {
        let newHeight = height / 2, newWidth = width / 2, size = newHeight * newWidth
        var around = [Float](repeating: 0, count: from * 9 * size), output = [Float](repeating: 0, count: to * size)
        around.withUnsafeMutableBufferPointer { around in
            input.withUnsafeBufferPointer { input in
                for source in 0..<from {
                    for place in 0..<9 {
                        let down = place / 3 - 1, right = place % 3 - 1, line = around.baseAddress! + (source * 9 + place) * size
                        for y in 0..<newHeight where 0..<height ~= y * 2 + down {
                            let row = input.baseAddress! + (source * height + y * 2 + down) * width
                            for x in (right < 0 ? 1 : 0)..<newWidth { line[y * newWidth + x] = row[x * 2 + right] }
                        }
                    }
                }
            }
        }
        vDSP_mmul(weights, 1, around, 1, &output, 1, vDSP_Length(to), vDSP_Length(size), vDSP_Length(from * 9))
        for channel in 0..<to { for index in channel * size..<(channel + 1) * size { output[index] = max(0, output[index] + bias[channel]) } }
        return output
    }

    private static let transform = vDSP.FFT(log2n: 9, radix: .radix2, ofType: DSPSplitComplex.self)!
    private static let window = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized, count: 400, isHalfWindow: false)
    private static let filters: [(first: Int, weights: [Float])] = {
        func mel(_ hertz: Double) -> Double { 2595 * log10(1 + hertz / 700) }
        let edges = (0...bands + 1).map { index -> Double in
            let value = mel(80) + (mel(7600) - mel(80)) * Double(index) / Double(bands + 1)
            return 700 * (pow(10, value / 2595) - 1) / rate * 512
        }
        return (0..<bands).map { band in
            let (low, middle, high) = (edges[band], edges[band + 1], edges[band + 2])
            let first = Int(low), last = min(255, Int(high) + 1)
            return (first, (first...last).map { Float(max(0, min((Double($0) - low) / (middle - low), (high - Double($0)) / (high - middle)))) })
        }
    }()

    /// The same for every loudness.
    static func features(_ sound: [Float]) -> [Float] {
        let output = spectrum(sound, frames: frames)
        let mean = vDSP.mean(output), spread = max(0.5, sqrt(vDSP.meanSquare(vDSP.add(-mean, output))))
        return output.map { ($0 - mean) / spread }
    }

    /// How much of each pitch there is over time, every 0.01 seconds.
    static func spectrum(_ sound: [Float], frames: Int, _ filters: [(first: Int, weights: [Float])] = filters) -> [Float] {
        let bands = filters.count
        var output = [Float](repeating: 0, count: frames * bands)
        var real = [Float](repeating: 0, count: 256), imaginary = real, power = real
        var frame = [Float](repeating: 0, count: 512)
        for index in 0..<frames {
            let start = index * 160
            for position in 0..<400 { frame[position] = sound[start + position] * window[position] }
            real.withUnsafeMutableBufferPointer { realPart in
                imaginary.withUnsafeMutableBufferPointer { imaginaryPart in
                    var split = DSPSplitComplex(realp: realPart.baseAddress!, imagp: imaginaryPart.baseAddress!)
                    frame.withUnsafeBytes { vDSP_ctoz($0.bindMemory(to: DSPComplex.self).baseAddress!, 2, &split, 1, 256) }
                    transform.forward(input: split, output: &split)
                    split.imagp[0] = 0
                    vDSP_zvmags(&split, 1, &power, 1, 256)
                }
            }
            for (band, filter) in filters.enumerated() {
                var sum: Float = 0
                for (offset, weight) in filter.weights.enumerated() { sum += power[filter.first + offset] * weight }
                output[index * bands + band] = log(sum + 1e-9)
            }
        }
        return output
    }
}
