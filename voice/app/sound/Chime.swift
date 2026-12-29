import AppKit

/// The short, soft sound that says "I'm listening": two rising notes, like a small bell. And the one of a timer.
enum Chime {
    /// How loud, from 0 to 1. 0 is off.
    static var level = 1.0

    private static let sound = make([(0, 659.25), (0.075, 987.77)], length: 0.32)  // E5, B5
    /// Three high notes, three times.
    private static let bell = make([0, 0.16, 0.32, 1.1, 1.26, 1.42, 2.2, 2.36, 2.52].map { (start: $0, pitch: 1_318.5) }, length: 3)

    private static func make(_ notes: [(start: Double, pitch: Double)], length: Double) -> NSSound? {
        let rate = 44_100.0
        let samples = (0..<Int(rate * length)).map { index -> Int16 in
            let time = Double(index) / rate
            let level = notes.reduce(0.0) { sum, note in
                let age = time - note.start
                guard age > 0 else { return sum }
                let shape = min(age / 0.004, 1) * exp(-age * 16)  // no click at the start, then fades
                return sum + shape * (sin(2 * .pi * note.pitch * age) + 0.18 * sin(4 * .pi * note.pitch * age))
            }
            return Int16(level * min((length - time) / 0.02, 1) * 9_000)
        }
        return NSSound(data: wave(samples, rate: Int(rate)))
    }

    /// At night, when nobody has used the Mac for a while, somebody may be asleep. A noise can be like its name, and must not wake them.
    static func isNight(hour: Int, idle: Double) -> Bool { (hour >= 23 || hour < 7) && idle > 600 }
    static var isNight: Bool {
        isNight(hour: Calendar.current.component(.hour, from: .now), idle: CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!))
    }

    static func play() {
        guard level > 0 else { return }
        sound?.volume = Float((isNight ? 0.12 : 0.6) * level)
        sound?.stop()
        sound?.play()
    }

    /// Somebody has set it and waits for it, maybe in another room: louder, the same at night, and never fully off.
    static func ring() {
        bell?.volume = Float(max(level, 0.3))
        bell?.stop()
        bell?.play()
    }

    static func endRing() { bell?.stop() }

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
