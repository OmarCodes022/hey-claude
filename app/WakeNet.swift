import Accelerate
import Foundation

/// A tiny network that knows the sound of one word. It looks at the last second of sound.
/// The input is made independent of loudness, so a whisper looks the same as a shout.
struct WakeNet {
    static let rate = 16_000.0, samples = 15_600, frames = 96, bands = 40
    static let channels = [1, 24, 32, 48], hidden = 48
    /// Sizes of the weights, in the order they are stored.
    static var sizes: [Int] {
        var all: [Int] = []
        for layer in 1..<channels.count { all += [channels[layer] * channels[layer - 1] * 9, channels[layer]] }
        return all + [hidden * channels.last! * 12 * 5, hidden, hidden, 1]
    }

    private var weights: [[Float]] = []

    init?(_ data: Data) {
        let floats = data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        guard floats.count == Self.sizes.reduce(0, +) else { return nil }
        var start = 0
        for size in Self.sizes { weights.append(Array(floats[start..<start + size])); start += size }
    }

    /// How sure it is that the word was just said, from 0 to 1.
    func score(_ sound: [Float]) -> Float {
        var input = Self.features(sound), height = Self.frames, width = Self.bands
        for layer in 1..<Self.channels.count {
            input = Self.convolve(input, height, width, Self.channels[layer - 1], Self.channels[layer],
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

    /// 3x3, every second position, then only what is positive.
    private static func convolve(_ input: [Float], _ height: Int, _ width: Int, _ from: Int, _ to: Int,
                                 _ weights: [Float], _ bias: [Float]) -> [Float] {
        let (newHeight, newWidth) = (height / 2, width / 2)
        var output = [Float](repeating: 0, count: to * newHeight * newWidth)
        for channel in 0..<to {
            for y in 0..<newHeight {
                for x in 0..<newWidth {
                    var sum = bias[channel]
                    for source in 0..<from {
                        for dy in 0..<3 {
                            let row = y * 2 + dy - 1
                            guard row >= 0, row < height else { continue }
                            for dx in 0..<3 {
                                let column = x * 2 + dx - 1
                                guard column >= 0, column < width else { continue }
                                sum += input[(source * height + row) * width + column]
                                    * weights[((channel * from + source) * 3 + dy) * 3 + dx]
                            }
                        }
                    }
                    output[(channel * newHeight + y) * newWidth + x] = max(0, sum)
                }
            }
        }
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
    static func spectrum(_ sound: [Float], frames: Int) -> [Float] {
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
