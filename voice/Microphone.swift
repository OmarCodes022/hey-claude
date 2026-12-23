import AVFoundation

/// Listens for the name, on this Mac only. Nothing it hears is kept or sent.
///
/// It uses a capture session and not AVAudioEngine, because that one goes silent as soon as a call starts. During a call
/// the microphone has three channels, and is about 15 times quieter.
final class Microphone: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate {
    private static let sure: Float = 0.75
    private static let looks = 3  // in a row, because a single one can be wrong
    private static let step = 1_280  // samples between two looks, 0.08 seconds
    private static let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: WakeNet.rate, channels: 1, interleaved: false)!

    private var session: AVCaptureSession?
    private let queue = DispatchQueue(label: "microphone")
    private var kind = AudioStreamBasicDescription()
    private let net: WakeNet?
    private let overNet: WakeNet?  // trained on the name under Claude's own voice
    private var own: [Int] = []  // for how many looks Claude's own sound was like its name, lately
    /// What Claude says right now, while it can be heard. Then your name for it is buried under its voice.
    var isTalkedOver = false
    var voice: Playback?
    private var converter: AVAudioConverter?
    private var source: AVAudioFormat?
    private var recent = [Float](repeating: 0, count: WakeNet.samples)
    private var fresh = 0
    private var hits = 0
    private var calledAt = Date.distantPast
    private var levels: [Float] = []  // of the last three seconds
    private var gain = Gain()
    private var loudAt = Date.distantPast
    private var loudFor = 0

    /// What other apps play. A name in a video is not a call.
    let playback = Playback()
    var onCall: () -> Void = {}
    var onAlmost: (_ looks: Int, _ own: Int) -> Void = { _, _ in }  // it could have been the name
    /// likeness: how much the last second is like something another app played. Only while comparing, because it costs power.
    var onSound: (_ sound: AVAudioPCMBuffer, _ likeness: Float?) -> Void = { _, _ in }
    var isComparing = false
    private var likeness: Float?
    var onLevel: (Float) -> Void = { _ in }
    var hasNet: Bool { net != nil }
    /// Somebody is talking, or was a moment ago. Also when it cannot know yet, right after the microphone changed.
    var isVoice: Bool { isTalking || levels.count < 19 }
    var isTalking: Bool { -loudAt.timeIntervalSinceNow < 0.7 }
    /// Words, and not only a short sound or the end of what Claude said: half of the last 0.8 seconds were loud.
    var isSaying: Bool { loud.filter { $0 }.count >= 5 }
    private var loud: [Bool] = []

    /// Its name, when nothing has come out of it for three seconds. A room is never perfectly silent.
    var dead: String? { session != nil && Self.uptime - aliveAt > 3 ? AVCaptureDevice.default(for: .audio)?.localizedName ?? "the microphone" : nil }
    private var aliveAt = uptime
    private static var uptime: Double { ProcessInfo.processInfo.systemUptime }  // stands still while the Mac sleeps

    /// over: may be missing, then the usual one has to do.
    init(net: URL, over: URL) { (self.net, overNet) = (Self.load(net), Self.load(over)) }
    private static func load(_ file: URL) -> WakeNet? { (try? Data(contentsOf: file)).flatMap { WakeNet($0) } }

    func start() async -> Bool {
        guard await AVCaptureDevice.requestAccess(for: .audio) else { return false }
        await MainActor.run { listen() }
        return true
    }

    /// Lets go of the microphone while another app uses it.
    var isPaused = false {
        didSet {
            guard isPaused != oldValue else { return }
            listen()
        }
    }

    /// Also after another microphone was chosen in the system settings.
    func check() { if session != nil, AVCaptureDevice.default(for: .audio)?.uniqueID != device { listen() } }
    private var device: String?

    private func listen() {
        session?.stopRunning()
        session = nil
        guard !isPaused, let microphone = AVCaptureDevice.default(for: .audio), let input = try? AVCaptureDeviceInput(device: microphone)
        else { return }
        let new = AVCaptureSession(), output = AVCaptureAudioDataOutput()
        output.setSampleBufferDelegate(self, queue: queue)
        new.addInput(input)
        new.addOutput(output)
        (session, device, aliveAt) = (new, microphone.uniqueID, Self.uptime)
        queue.async { new.startRunning() }
    }

    func captureOutput(_: AVCaptureOutput, didOutput sample: CMSampleBuffer, from _: AVCaptureConnection) {
        guard let new = sample.formatDescription?.audioStreamBasicDescription, new.mBitsPerChannel == 32 else { return }
        if new.mChannelsPerFrame != kind.mChannelsPerFrame || new.mSampleRate != kind.mSampleRate { expect(new) }
        guard let source, let buffer = first(of: sample, as: source) else { return }
        if UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)).contains(where: { $0 != 0 }) { aliveAt = Self.uptime }
        hear(buffer)
        gain.apply(to: buffer)  // after the name, whose sound must not change
        onSound(buffer, likeness)
        likeness = nil
    }

    private func expect(_ new: AudioStreamBasicDescription) {
        kind = new
        source = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: new.mSampleRate, channels: 1, interleaved: false)
        converter = source.flatMap { AVAudioConverter(from: $0, to: Self.format) }
        (levels, gain) = ([], Gain())  // it is much louder or quieter now
    }

    /// Only the first channel.
    private func first(of sample: CMSampleBuffer, as format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let count = sample.numSamples, isFlat = kind.mFormatFlags & kAudioFormatFlagIsNonInterleaved != 0
        guard count > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)) else { return nil }
        buffer.frameLength = AVAudioFrameCount(count)
        let step = isFlat ? 1 : Int(kind.mChannelsPerFrame)
        try? sample.withAudioBufferList { list, _ in
            guard let from = list.first?.mData?.assumingMemoryBound(to: Float.self) else { return }
            for index in 0..<count { buffer.floatChannelData![0][index] = from[index * step] }
        }
        return buffer
    }

    private func hear(_ source: AVAudioPCMBuffer) {
        guard let converter, let buffer = Self.convert(source, with: converter, to: Self.format) else { return }
        recent += UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength))
        fresh += Int(buffer.frameLength)
        recent.removeFirst(max(0, recent.count - WakeNet.samples))
        guard fresh >= Self.step else { return }
        measure(sqrt(recent.suffix(fresh).reduce(0) { $0 + $1 * $1 } / Float(fresh)))
        fresh = 0
        if isComparing { likeness = playback.likeness(of: recent) }
        if isTalkedOver, let overNet, let voice { return listenOver(voice, with: overNet) }
        own = []
        hits = (net?.score(recent) ?? 0) > Self.sure ? hits + 1 : 0
        // Every time and not only once: said over other sound, a name is like that sound at first, and then it is not.
        guard hits >= Self.looks, -calledAt.timeIntervalSinceNow > 1.5, !playback.isSource(of: recent) else { return }
        found()
    }

    /// While Claude talks. Its own words can sound like its name too, but then they do so in its clean sound as well.
    private func listenOver(_ voice: Playback, with net: WakeNet) {
        own = own.suffix(Self.late) + [(voice.latest().map(net.score) ?? 0) > 0.9 ? (own.last ?? 0) + 1 : 0]
        let before = hits
        hits = net.score(recent) > 0.99 ? hits + 1 : 0
        if hits == 0, before > 1, -calledAt.timeIntervalSinceNow > 1.5 { DispatchQueue.main.async { [onAlmost, own] in onAlmost(before, own.max()!) } }
        guard hits >= 5, -calledAt.timeIntervalSinceNow > 1.5, own.max()! < Self.looks else { return }
        found()
    }
    private static let late = 20  // looks, 1.6 seconds: a wireless speaker plays that much later at most

    private func found() {
        calledAt = .now
        DispatchQueue.main.async { [weak self] in self?.onCall() }
    }

    /// Loud means well above the quietest moment of the last seconds, which is how the room itself sounds.
    private func measure(_ level: Float) {
        levels = levels.suffix(37) + [max(level, 1e-6)]
        let above = 20 * log10(levels.last! / levels.min()!)
        loudFor = above > 12 ? loudFor + 1 : 0
        loud = loud.suffix(9) + [above > 12]
        if loudFor >= 2 { loudAt = .now }
        DispatchQueue.main.async { [onLevel] in onLevel(min(1, max(0, (above - 6) / 24))) }
    }

    static func convert(_ buffer: AVAudioPCMBuffer, with converter: AVAudioConverter, to format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let size = AVAudioFrameCount(Double(buffer.frameLength) * format.sampleRate / buffer.format.sampleRate) + 32
        guard let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: size) else { return nil }
        var given = false
        converter.convert(to: output, error: nil) { _, status in
            status.pointee = given ? .noDataNow : .haveData
            defer { given = true }
            return given ? nil : buffer
        }
        return output.frameLength > 0 ? output : nil
    }
}
