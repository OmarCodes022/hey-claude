import Accelerate
import AVFoundation
import os

/// Listens for the name, on this Mac only. Nothing it hears is kept or sent.
///
/// It uses a capture session and not AVAudioEngine, because that one goes silent as soon as a call starts. During a call
/// the microphone has three channels, and is about 15 times quieter.
final class Microphone: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate {
    /// How easily its name wakes it, from 0 to 1, and 0.5 is what the net was tuned for.
    var easily = 0.5
    /// How sure it has to be that it heard the name.
    var sure: Float { Self.sure(easily, tuned: tuned) }
    private var tuned = WakeNet.Shape.small.sure
    static func sure(_ easily: Double, tuned: Float) -> Float {
        easily <= 0.5 ? tuned + (1 - tuned) * 0.8 * Float(1 - 2 * easily) : tuned - 0.35 * Float(2 * easily - 1)
    }
    var onScore: ((Float) -> Void)? { didSet { queue.async { [self, onScore] in scores = onScore } } }  // while somebody looks at it
    private var scores: ((Float) -> Void)?
    private static let step = 1_280  // samples between two looks, 0.08 seconds
    private static let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: WakeNet.rate, channels: 1, interleaved: false)!

    private var session: AVCaptureSession?
    private let queue = DispatchQueue(label: "microphone")
    private var kind = AudioStreamBasicDescription()
    private var net: WakeNet?
    private var ear: Ear
    private var over = EarOver()
    private var isLong = false  // it only answers to "Hey Claude"
    /// What Claude says right now, while it can be heard. Then your name for it is buried under its voice.
    var isTalkedOver = false
    var voice: Playback?
    private var converter: AVAudioConverter?
    private var source: AVAudioFormat?
    private var recent = [Float](repeating: 0, count: WakeNet.samples)
    private var cleaned = [Float](repeating: 0, count: Ear.samples)  // the same, without Claude's own voice
    private var fresh = 0
    private var calledAt = Date.distantPast
    private var levels: [Float] = []  // of the last three seconds
    private var gain = Gain()
    private var loudFor = 0

    /// What other apps play. A name in a video is not a call.
    let playback = Playback()
    /// Music and videos, to take them out of what it hears. Then your name for it is not buried under them.
    let music = Playback(of: OtherApps.media, removes: true)
    private var under: Under
    var onCall: () -> Void = {}
    var onSure: (Float) -> Void = { _ in }  // how sure the checker was that it was the name
    var onRefused: (Float) -> Void = { _ in }  // it sounded like the name, but the checker was only this sure
    /// likeness: how much the last second is like something another app played. Only while comparing, because it costs power.
    var onSound: (_ sound: AVAudioPCMBuffer, _ likeness: Float?) -> Void = { _, _ in }
    var isComparing = false
    private var likeness: Float?
    var onLevel: (Float) -> Void = { _ in }
    /// While it learns a voice: gets all sound, and then no name wakes it.
    var onLearn: (([Float]) -> Void)? { didSet { queue.async { [self, onLearn] in 
        learns = onLearn
        forget()  // the last name it learned from is no call
    } } }
    /// Only on its queue. What was heard before a pause must not wake it after.
    private func forget() {
        (over, fresh, under) = (EarOver(), 0, Under(ear.checker))
        ear.forget()
        recent = [Float](repeating: 0, count: WakeNet.samples)
        cleaned = [Float](repeating: 0, count: Ear.samples)
    }
    private var learns: (([Float]) -> Void)?
    private(set) var hasNet = false
    /// Somebody is talking, or was a moment ago. Also when it cannot know yet, right after the microphone changed.
    var isVoice: Bool { isTalking || heard.withLock(\.isNew) }
    var isTalking: Bool { -heard.withLock(\.loudAt).timeIntervalSinceNow < 0.7 }
    var quietFor: Double { -heard.withLock(\.loudAt).timeIntervalSinceNow }
    /// Words, and not only a short sound or the end of what Claude said: half of the last 0.8 seconds were loud.
    var isSaying: Bool { heard.withLock(\.isSaying) }
    private var loud: [Bool] = []
    /// What the rest of the app may read at any time, while the sound goes on coming in.
    private struct Heard { var loudAt = Date.distantPast, isNew = true, isSaying = false }
    private let heard = OSAllocatedUnfairLock(initialState: Heard())

    /// Its name, when nothing has come out of it for six seconds: when a call begins, it can take a while. A room is never perfectly silent.
    var dead: String? { (session != nil || mayListen && isNeeded && !isPaused) && Self.uptime - aliveAt > 6 ? AVCaptureDevice.default(for: .audio)?.localizedName ?? "the microphone" : nil }
    private var aliveAt = uptime
    private static var uptime: Double { ProcessInfo.processInfo.systemUptime }  // stands still while the Mac sleeps

    init(net: URL, checker: URL, isLong: Bool) {
        (self.net, ear, self.isLong) = (Self.load(net), Ear(.load(own: checker)), isLong)
        under = Under(ear.checker)
        (hasNet, tuned) = (self.net != nil, (self.net?.shape ?? .small).sure)
    }
    /// Another name, or a newer sound of it.
    func use(net: URL, checker: URL, isLong: Bool) {
        let new = Self.load(net), newEar = Ear(.load(own: checker))
        (hasNet, tuned) = (new != nil, (new?.shape ?? .small).sure)
        queue.async { [self] in (self.net, over, ear, under, self.isLong) = (new, EarOver(), newEar, Under(newEar.checker), isLong) }
    }
    private static func load(_ file: URL) -> WakeNet? { (try? Data(contentsOf: file)).flatMap { WakeNet($0) } }

    func start() async -> Bool {
        guard await AVCaptureDevice.requestAccess(for: .audio) else { return false }
        await MainActor.run { if !mayListen { mayListen = true; listen() } }
        return true
    }

    /// You want it to hear nothing.
    var isPaused = false {
        didSet {
            guard isPaused != oldValue else { return }
            listen()
        }
    }
    /// Another app uses the microphone. Then it only listens for its name: what you say there is not for Claude, and a "yes" is no answer to him.
    var isShared = false
    var isAway: Bool { isPaused || isShared }

    /// Push to talk does not need it all the time.
    var isNeeded = true {
        didSet { if isNeeded != oldValue, mayListen { listen() } }
    }
    private var mayListen = false
    /// Whether its name counts.
    var wakes = true
    var isNight = false  // and nobody is there

    /// Also after another microphone was chosen in the system settings.
    /// One that went away or stopped is tried again, more and more seldom.
    func check() {
        guard mayListen, isNeeded, !isPaused else { return tries = 0 }
        let now = AVCaptureDevice.default(for: .audio)?.uniqueID
        if session != nil, now != device { tries = 0; return listen() }
        guard session == nil || dead != nil else { return tries = 0 }
        guard Self.uptime - triedAt > min(60, 5 * pow(2, Double(tries))) else { return }
        tries += 1
        if now != nil { listen() }
    }
    /// The other app is done. When nothing came in at the end, for example because it had changed the microphone, begin anew at once.
    func wake() { if mayListen, dead != nil { tries = 0; listen() } }
    private var tries = 0, triedAt = 0.0
    private var device: String?

    private func listen() {
        triedAt = Self.uptime
        session?.stopRunning()
        session = nil
        queue.async { [self] in forget() }
        guard isNeeded else { return }
        guard !isPaused, let microphone = AVCaptureDevice.default(for: .audio), let input = try? AVCaptureDeviceInput(device: microphone)
        else { return }
        let new = AVCaptureSession(), output = AVCaptureAudioDataOutput()
        output.setSampleBufferDelegate(self, queue: queue)
        new.addInput(input)
        new.addOutput(output)
        (session, device) = (new, microphone.uniqueID)
        if tries == 0 { aliveAt = Self.uptime }  // else it still counts as silent until there is sound
        queue.async { new.startRunning() }
    }

    func captureOutput(_: AVCaptureOutput, didOutput sample: CMSampleBuffer, from _: AVCaptureConnection) {
        guard let new = sample.formatDescription?.audioStreamBasicDescription, new.mBitsPerChannel == 32 else { return }
        if new.mChannelsPerFrame != kind.mChannelsPerFrame || new.mSampleRate != kind.mSampleRate { expect(new) }
        guard let source, let buffer = first(of: sample, as: source) else { return }
        if UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)).contains(where: { $0 != 0 }) { aliveAt = Self.uptime }
        hear(buffer)
        guard !isShared else { return likeness = nil }
        gain.apply(to: buffer)  // after the name, whose sound must not change
        onSound(buffer, likeness)
        likeness = nil
    }

    private func expect(_ new: AudioStreamBasicDescription) {
        kind = new
        source = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: new.mSampleRate, channels: 1, interleaved: false)
        converter = source.flatMap { AVAudioConverter(from: $0, to: Self.format) }
        (levels, gain) = ([], Gain())  // it is much louder or quieter now
        heard.withLock { $0.isNew = true }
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
        let sound = UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength))
        recent += sound
        ear.hear(sound)
        if let voice {
            cleaned += voice.echo.hear(sound)
            cleaned.removeFirst(max(0, cleaned.count - Ear.samples))
        }
        under.hear(music.echo.hear(sound))
        fresh += Int(buffer.frameLength)
        recent.removeFirst(max(0, recent.count - WakeNet.samples))
        guard fresh >= Self.step else { return }
        if !isShared { measure(vDSP.rootMeanSquare(recent.suffix(fresh))) }
        let new = Array(recent.suffix(fresh))
        fresh = 0
        if let learns { return isShared ? () : learns(new) }
        if isComparing { likeness = playback.likeness(of: recent) }
        guard wakes else { return }
        if isTalkedOver, let voice, let net, let checker = ear.checker {
            ear.rest()
            let isName = over.isName([ear.sound] + (voice.echo.isReady ? [cleaned] : []), own: voice.latest(Ear.samples), net: net, checker: checker,
                                     certain: isLong ? Checker.certainLongOver : net.shape.certainOver, isLong: isLong)
            if isName, -calledAt.timeIntervalSinceNow > 1.5 { found() }
            return
        }
        over = EarOver()
        let score = net?.score(recent) ?? 0
        let shape = net?.shape ?? .small, certain = Self.sure(easily, tuned: isLong ? Checker.certainLong : isNight ? shape.certainAtNight : shape.certain)
        let isName = ear.isName(score, by: shape, sure: sure, certain: certain, isLong: isLong)
        if let scores { DispatchQueue.main.async { [shown = ear.shown(score)] in scores(shown) } }
        if let refused = ear.refused { DispatchQueue.main.async { [onRefused] in onRefused(refused) } }
        // Every time and not only once: said over other sound, a name is like that sound at first, and then it is not.
        let isRaw = isName && -calledAt.timeIntervalSinceNow > 1.5 && !playback.isSource(of: recent)
        let isUnder = net.map { under.isName(music, net: $0, sure: sure, certain: isLong ? Self.sure(easily, tuned: Checker.certainLongUnder) : certain, isLong: isLong) } ?? false
        guard isRaw || isUnder && -calledAt.timeIntervalSinceNow > 1.5 else { return }
        DispatchQueue.main.async { [onSure, opinion = isRaw ? ear.opinion : under.opinion] in onSure(opinion) }
        found()
    }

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
        heard.withLock { [loudFor, isNew = levels.count < 19, isSaying = loud.filter { $0 }.count >= 5] in
            if loudFor >= 2 { $0.loudAt = .now }
            ($0.isNew, $0.isSaying) = (isNew, isSaying)
        }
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
