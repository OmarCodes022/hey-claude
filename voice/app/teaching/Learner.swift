import AVFoundation
import MetalPerformanceShadersGraph

/// Teaches the net for everybody one voice, from a few recordings of the name. On this Mac only.
enum Learner {
    static var folder = Bundle.main.resourceURL!
    static var everybody: WakeNet? { (try? Data(contentsOf: folder.appendingPathComponent("everybody.bin"))).flatMap { WakeNet($0) } }
    private static let batch = 128, rounds = 4, own = 600, others = 10_000, size = WakeNet.frames * WakeNet.bands
    enum Problem: Error { case material }

    /// Takes some seconds.
    static func learn(_ words: [[Float]]) throws -> Data {
        guard let net = everybody, let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let pieces = try (NSData(contentsOf: folder.appendingPathComponent("others.lzma")).decompressed(using: .lzma) as Data?), pieces.count == others * (1 + size / 2)
        else { throw Problem.material }
        let variations = Variations(words: words, talk: try talk())
        var mine = [[Float]](repeating: [], count: own)
        mine.withUnsafeMutableBufferPointer { all in
            nonisolated(unsafe) let all = all
            DispatchQueue.concurrentPerform(iterations: own) { all[$0] = WakeNet.features(variations.next()) }
        }
        let trainer = Trainer(net, on: device, queue, batch: batch)
        for _ in 0..<rounds {
            let order = Array(0..<others + own).shuffled()
            for start in stride(from: 0, to: order.count - batch + 1, by: batch) {
                let some = order[start..<start + batch]
                let sounds = some.flatMap { $0 < others ? other($0, in: pieces) : mine[$0 - others] }
                trainer.step(sounds, some.map { $0 >= others || pieces[$0] == 1 ? 0.99 : 0.01 })
            }
        }
        return trainer.weights
    }

    /// Sounds of other people, with the name and without it. Kept as 16 steps for each number.
    private static func other(_ index: Int, in pieces: Data) -> [Float] {
        let start = others + index * size / 2
        return pieces[start..<start + size / 2].flatMap { [value($0 & 15), value($0 >> 4)] }
    }
    private static func value(_ step: UInt8) -> Float { Float(step) / 15 * 7.5 - 3 }

    static func talk() throws -> [Float] {
        let file = try AVAudioFile(forReading: folder.appendingPathComponent("talk.m4a"), commonFormat: .pcmFormatFloat32, interleaved: false)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)) else { throw Problem.material }
        try file.read(into: buffer)
        return Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
    }
}
