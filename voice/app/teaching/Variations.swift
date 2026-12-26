import Accelerate
import Foundation

/// Makes many from a few: the same word, but faster, further away, in another room, or while somebody talks.
struct Variations {
    private static let rate = Int(WakeNet.rate)
    private static let length = 32_768
    private static let transform = vDSP.FFT(log2n: 15, radix: .radix2, ofType: DSPSplitComplex.self)!
    let words: [[Float]]
    let talk: [Float]
    var size = WakeNet.samples
    /// Where the word ends, as a part of all.
    var ends: ClosedRange<Float> = 0.6...1.04, speeds: ClosedRange<Float> = 0.82...1.22
    /// Hundredths of a second for the room to fade away.
    var fading = 12

    /// A piece of sound that ends with the word, or a moment after it.
    func next() -> [Float] {
        var sound = place(words.randomElement()!)
        if Bool.random() {
            let start = Int.random(in: 0..<talk.count - size), other = color(Array(talk[start..<start + size]))
            sound = vDSP.add(sound, vDSP.multiply(decibels(.random(in: -20...4)) / Self.level(other), other))
        }
        sound = vDSP.add(sound, vDSP.multiply(decibels(.random(in: -52 ... -3)), noise()))
        return vDSP.multiply(0.5 / max(1e-6, vDSP.maximumMagnitude(sound)), sound)
    }

    /// How loud the loudest 0.2 seconds are.
    static func level(_ sound: [Float]) -> Float {
        let parts = stride(from: 0, to: sound.count - 799, by: 800).map { vDSP.rootMeanSquare(sound[$0..<$0 + 800]) }.sorted()
        return max(1e-6, parts.isEmpty ? vDSP.rootMeanSquare(sound) : vDSP.mean(parts.suffix(4)))
    }

    private func decibels(_ value: Float) -> Float { pow(10, value / 20) }
    private func chance(_ part: Double) -> Bool { .random(in: 0..<1) < part }

    private func place(_ word: [Float]) -> [Float] {
        let speed = Float.random(in: speeds)
        let steps = vDSP.ramp(withInitialValue: Float(0), increment: speed, count: Int(Float(word.count - 1) / speed))
        var sound = color(Array((vDSP.linearInterpolate(elementsOf: word + [0], using: steps) + [Float](repeating: 0, count: Self.rate * fading / 100)).suffix(Self.length)))  // a slow name, made slower, can be too long
        if chance(0.2) {  // too loud for the microphone
            let push = Float.random(in: 1.5...5) / max(1e-6, vDSP.maximumMagnitude(sound))
            sound = vForce.tanh(vDSP.multiply(push, sound))
        }
        sound = vDSP.divide(sound, Self.level(sound))
        let end = Int(Float(size) * .random(in: max(ends.lowerBound, min(1, Float(sound.count) / Float(size)))...ends.upperBound))
        let tail = Array(sound.suffix(end)), start = end - tail.count
        let framed = [Float](repeating: 0, count: start) + tail + [Float](repeating: 0, count: size)
        return Array(framed.prefix(size))
    }

    /// Another microphone, and another room.
    private func color(_ sound: [Float]) -> [Float] {
        var new = sound
        if chance(0.6) {
            let part = Float.random(in: -0.7...0.7)
            new = [sound[0]] + vDSP.add(sound.dropFirst(), vDSP.multiply(part, sound.dropLast()))
        }
        if chance(0.35) {
            let points = (0..<9).map { _ in decibels(.random(in: -9...9)) }, half = Self.length / 2
            let gains = (0..<half).map { index -> Float in
                let at = Float(index) / Float(half) * 8, low = Int(at)
                return points[low] + (points[min(8, low + 1)] - points[low]) * (at - Float(low))
            }
            new = Self.filter(new) { real, imaginary in vDSP.multiply(real, gains, result: &real); vDSP.multiply(imaginary, gains, result: &imaginary) }
        }
        if chance(0.65) {
            let count = Int(Float(Self.rate) * .random(in: 0.03...0.45))
            var room = zip(Self.random(count), vDSP.ramp(withInitialValue: Float(0), increment: -6 / Float(count), count: count)).map { $0 * exp($1) }
            room[0] = .random(in: 1.2...8)
            new = Self.echo(new, room)
        }
        return new
    }

    /// A room, a fan or a hum.
    private func noise() -> [Float] {
        let slope = Float.random(in: 0...2) / 2
        var sound = Self.filter(Self.random(size)) { real, imaginary in
            let gains = real.indices.map { pow(Float(max(1, $0)), -slope) }
            vDSP.multiply(real, gains, result: &real)
            vDSP.multiply(imaginary, gains, result: &imaginary)
            (real[0], imaginary[0]) = (0, 0)
        }
        if chance(0.25) {
            let pitch = Float.random(in: 48...240), loud = Float.random(in: 0.2...1.5) * vDSP.rootMeanSquare(sound)
            for part in 1..<6 {
                let step = 2 * Float.pi * pitch * Float(part) / Float(Self.rate)
                let wave = vForce.sin(vDSP.ramp(withInitialValue: .random(in: 0...6), increment: step, count: sound.count))
                sound = vDSP.add(sound, vDSP.multiply(loud / Float(part), wave))
            }
        }
        return vDSP.divide(sound, Self.level(sound))
    }

    private static func random(_ count: Int) -> [Float] {
        (0..<count).map { _ in sqrt(-2 * log(.random(in: 1e-7..<1))) * cos(2 * .pi * .random(in: 0..<1)) }
    }

    private static func echo(_ sound: [Float], _ room: [Float]) -> [Float] {
        let (real, imaginary) = spectrum(room)
        return filter(sound) { a, b in
            // The first two numbers are two real ones, and not one complex one.
            let first = (a[0] * real[0], b[0] * imaginary[0])
            let c = vDSP.subtract(vDSP.multiply(a, real), vDSP.multiply(b, imaginary))
            b = vDSP.add(vDSP.multiply(a, imaginary), vDSP.multiply(b, real))
            a = c
            (a[0], b[0]) = first
        }
    }

    private static func filter(_ sound: [Float], _ change: (inout [Float], inout [Float]) -> Void) -> [Float] {
        var (real, imaginary) = spectrum(sound)
        change(&real, &imaginary)
        var output = [Float](repeating: 0, count: length)
        real.withUnsafeMutableBufferPointer { real in
            imaginary.withUnsafeMutableBufferPointer { imaginary in
                var split = DSPSplitComplex(realp: real.baseAddress!, imagp: imaginary.baseAddress!)
                transform.inverse(input: split, output: &split)
                output.withUnsafeMutableBytes { vDSP_ztoc(&split, 1, $0.bindMemory(to: DSPComplex.self).baseAddress!, 2, vDSP_Length(length / 2)) }
            }
        }
        return vDSP.divide(output.prefix(sound.count), Float(2 * length))
    }

    private static func spectrum(_ sound: [Float]) -> ([Float], [Float]) {
        let padded = sound + [Float](repeating: 0, count: length - sound.count)
        var real = [Float](repeating: 0, count: length / 2), imaginary = real
        real.withUnsafeMutableBufferPointer { real in
            imaginary.withUnsafeMutableBufferPointer { imaginary in
                var split = DSPSplitComplex(realp: real.baseAddress!, imagp: imaginary.baseAddress!)
                padded.withUnsafeBytes { vDSP_ctoz($0.bindMemory(to: DSPComplex.self).baseAddress!, 2, &split, 1, vDSP_Length(length / 2)) }
                transform.forward(input: split, output: &split)
            }
        }
        return (real, imaginary)
    }
}
