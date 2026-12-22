import AppKit

/// The short, soft sound that says "I'm listening": two rising notes, like a small bell.
enum Chime {
    private static let sound: NSSound? = {
        let rate = 44_100.0
        let notes = [(start: 0.0, pitch: 659.25), (start: 0.075, pitch: 987.77)]  // E5, B5
        let samples = (0..<Int(rate * 0.32)).map { index -> Int16 in
            let time = Double(index) / rate
            let level = notes.reduce(0.0) { sum, note in
                let age = time - note.start
                guard age > 0 else { return sum }
                let shape = min(age / 0.004, 1) * exp(-age * 16)  // no click at the start, then fades
                return sum + shape * (sin(2 * .pi * note.pitch * age) + 0.18 * sin(4 * .pi * note.pitch * age))
            }
            return Int16(level * min((0.32 - time) / 0.02, 1) * 9_000)
        }
        let sound = NSSound(data: wave(samples, rate: Int(rate)))
        sound?.volume = 0.6
        return sound
    }()

    static func play() {
        sound?.stop()
        sound?.play()
    }

    private static func wave(_ samples: [Int16], rate: Int) -> Data {
        func bytes<T: FixedWidthInteger>(_ value: T) -> Data { withUnsafeBytes(of: value.littleEndian) { Data($0) } }
        let size = samples.count * 2
        var data = Data("RIFF".utf8) + bytes(UInt32(36 + size)) + Data("WAVEfmt ".utf8) + bytes(UInt32(16))
        data += bytes(UInt16(1)) + bytes(UInt16(1)) + bytes(UInt32(rate)) + bytes(UInt32(rate * 2))
        data += bytes(UInt16(2)) + bytes(UInt16(16)) + Data("data".utf8) + bytes(UInt32(size))
        samples.forEach { data += bytes($0) }
        return data
    }
}
