import Accelerate

/// One short moment of sound, split into its pitches. Four of them overlap at any time, so that they join without a click.
struct Spectrum {
    static let size = 512, step = 128
    var re: [Float], im: [Float]  // the first one is not used: it is no pitch

    private static let transform = vDSP.FFT(log2n: 9, radix: .radix2, ofType: DSPSplitComplex.self)!
    private static let window = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized, count: size, isHalfWindow: false).map { sqrt($0) }

    init(_ sound: ArraySlice<Float>) {
        (re, im) = ([Float](repeating: 0, count: 256), [Float](repeating: 0, count: 256))
        let shaped = vDSP.multiply(sound, Self.window)
        Self.with(&re, &im) { split in
            shaped.withUnsafeBytes { vDSP_ctoz($0.bindMemory(to: DSPComplex.self).baseAddress!, 2, &split, 1, 256) }
            Self.transform.forward(input: split, output: &split)
        }
        vDSP.multiply(0.5, re, result: &re)
        vDSP.multiply(0.5, im, result: &im)
    }

    /// Its sound, to be added to that of its neighbours.
    func sound() -> [Float] {
        var (re, im) = (re, im), output = [Float](repeating: 0, count: Self.size)
        Self.with(&re, &im) { split in
            Self.transform.inverse(input: split, output: &split)
            output.withUnsafeMutableBytes { vDSP_ztoc(&split, 1, $0.bindMemory(to: DSPComplex.self).baseAddress!, 2, 256) }
        }
        return vDSP.multiply(1 / Float(Self.size) / 2, vDSP.multiply(output, Self.window))
    }

    /// How loud it is in four parts, to find out how much later the microphone hears it.
    var loudness: SIMD4<Float> {
        func part(_ range: Range<Int>) -> Float { log((vDSP.sumOfSquares(re[range]) + vDSP.sumOfSquares(im[range])) / Float(range.count) + 1e-9) }
        return [part(5..<15), part(15..<35), part(35..<70), part(70..<130)]
    }

    private static func with(_ re: inout [Float], _ im: inout [Float], _ work: (inout DSPSplitComplex) -> Void) {
        re.withUnsafeMutableBufferPointer { re in im.withUnsafeMutableBufferPointer { im in
            var split = DSPSplitComplex(realp: re.baseAddress!, imagp: im.baseAddress!)
            work(&split)
        } }
    }
}
