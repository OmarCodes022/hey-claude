import AVFoundation

/// Listens for the sound of "Claude" (or "Hey Claude") all the time, and for "send" while a request is open.
/// It knows when they were said, not what else was. That also works for a quiet or far voice.
final class WordSounds {
    private static let sure: Float = 0.75
    private static let step = 1_280  // samples between two looks, 0.08 seconds
    private static let rest = 1.5  // seconds before the same word counts again
    private static let silence = 0.8  // seconds after "send", or it was part of a sentence

    private static let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: WakeNet.rate, channels: 1, interleaved: false)!

    private var converter: AVAudioConverter?
    private var nets: [String: WakeNet] = [:]
    private var hits: [String: Int] = [:]
    private var recent = [Float](repeating: 0, count: WakeNet.samples)
    private var levels: [Float] = []  // loudness of the last second, one for each step
    private var fresh = 0
    private var heard = 0  // samples so far, which is also the clock of the recognizers
    private var sentAt: Double?
    private var loudness: Float = 0  // of that "send"
    private var calledAt: Double?

    /// What the Mac plays by itself. A name in a video is not a call.
    let playback = Playback()
    private(set) var isPlayback = false  // what the microphone hears now comes from the speaker
    /// The same for the last three seconds, since the recognizers are late.
    var wasPlayback: Bool { recentLooks.filter { $0 }.count * 2 > recentLooks.count }
    private var recentLooks: [Bool] = []
    private var looks = 0
    var onCall: () -> Void = {}
    var onSend: () -> Void = {}
    /// A request is open, so the name can come up in it.
    var isOpen = false { didSet { if isOpen != oldValue { sentAt = nil } } }

    /// Which trained networks to use, by "call" and "send". Without them, only the recognizers can notice the words.
    func use(_ paths: [String: String]) {
        nets = paths.compactMapValues { (try? Data(contentsOf: URL(fileURLWithPath: $0))).flatMap { WakeNet($0) } }
    }

    /// The kind of sound that comes in.
    func expect(_ source: AVAudioFormat) { converter = AVAudioConverter(from: source, to: Self.format) }

    /// Takes the sound as it is. Turning it up on the way would change the shape of the words.
    func hear(_ source: AVAudioPCMBuffer) {
        guard let converter, let buffer = Microphone.convert(source, with: converter, to: Self.format) else { return }
        let count = Int(buffer.frameLength)
        recent += UnsafeBufferPointer(start: buffer.floatChannelData![0], count: count)
        heard += count
        fresh += count
        recent.removeFirst(max(0, recent.count - WakeNet.samples))
        guard fresh >= Self.step else { return }
        let level = sqrt(recent.suffix(fresh).reduce(0) { $0 + $1 * $1 } / Float(fresh))
        levels = levels.suffix(11) + [level]
        fresh = 0
        let now = Double(heard) / WakeNet.rate
        looks += 1
        if looks % 4 == 0 {
            isPlayback = playback.isSource(of: recent)
            recentLooks = recentLooks.suffix(8) + [isPlayback]
        }
        if isOpen {
            watchForSend(now, level)
        } else if isSaid("call"), now - (calledAt ?? -9) > Self.rest {
            guard !playback.isSource(of: recent) else { return }
            calledAt = now
            onCall()
        }
    }

    private func watchForSend(_ now: Double, _ level: Float) {
        if let sentAt {
            if now - sentAt > 0.2, level > loudness * 0.35 { self.sentAt = nil }  // the sentence goes on
            if now - sentAt > Self.silence {
                self.sentAt = nil
                onSend()
            }
        } else if isSaid("send") {
            sentAt = now
            loudness = levels.max() ?? level
        }
    }

    /// Twice in a row, because a single look can be wrong.
    private func isSaid(_ word: String) -> Bool {
        guard let net = nets[word] else { return false }
        hits[word] = net.score(recent) > Self.sure ? hits[word, default: 0] + 1 : 0
        return hits[word] == 2
    }

    /// What was said after the last call, or nil if that is not known. The name itself starts well before the call.
    func rest(of text: AttributedString) -> String? {
        guard let calledAt else { return nil }
        var rest = ""
        for run in text.runs {
            guard let start = run.audioTimeRange?.start.seconds else { continue }
            if start >= calledAt - 0.3 { rest += String(text[run.range].characters) }
        }
        return rest.trimmingCharacters(in: .whitespaces)
    }
}
