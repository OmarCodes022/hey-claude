import CoreAudio

/// Which apps have only just begun to play. A video may start with the name, and in its first moments there is nothing yet to compare it with.
/// Times are the uptime of the Mac, which nobody sets back.
struct NewSounds {
    static let isNew = 2.0  // seconds, until it can be compared, also on a speaker that plays late
    private static let pause = 3.0  // whoever is quiet for less goes on: pings and short sounds must not make the name deaf again and again
    private var playing: Set<AudioObjectID> = []
    private var began: [AudioObjectID: Double] = [:], ended: [AudioObjectID: Double] = [:]

    /// Call this with every look.
    mutating func follow(_ now: [AudioObjectID], at time: Double) {
        let now = Set(now)
        for id in playing.subtracting(now) { ended[id] = time }
        for id in now.subtracting(playing) where time - (ended[id] ?? -.infinity) > Self.pause { began[id] = time }
        ended = ended.filter { !now.contains($0.key) && time - $0.value <= Self.pause }
        began = began.filter { now.contains($0.key) || ended[$0.key] != nil }
        playing = now
    }

    func has(among now: [AudioObjectID], at time: Double) -> Bool { now.contains { id in began[id].map { time - $0 < Self.isNew } ?? true } }
}
