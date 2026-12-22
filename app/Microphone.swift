import AVFoundation
import Speech

/// Turns the microphone into live text with the speech recognition built into macOS. Audio stays on the Mac.
final class Microphone {
    private let engine = AVAudioEngine()
    private let transcriber = SpeechTranscriber(
        locale: Locale(identifier: "en-US"), transcriptionOptions: [],
        reportingOptions: [.volatileResults, .fastResults], attributeOptions: [.audioTimeRange])
    /// Less accurate but quicker, so it is only used to notice "Claude" early.
    private let scout = DictationTranscriber(
        locale: Locale(identifier: "en-US"), contentHints: [.farField], transcriptionOptions: [],
        reportingOptions: [.volatileResults, .frequentFinalization], attributeOptions: [.audioTimeRange])
    private lazy var analyzers = [SpeechAnalyzer(modules: [transcriber]), SpeechAnalyzer(modules: [scout])]
    private var inputs: [AsyncStream<AnalyzerInput>.Continuation] = []
    private var format: AVAudioFormat?
    private var isReady = false
    private var names: [String] = []
    private var unheard = 0.0
    private let gain = Gain()
    let words = WordSounds()

    /// A lot of sound but no text for a long time means the recognizers are stuck.
    var seemsDeaf: Bool { unheard > 40 }

    /// The text, what came after the last call, and whether it is final.
    var onText: (String, String?, Bool) -> Void = { _, _, _ in }
    var onEarly: (String, Bool) -> Void = { _, _ in }
    var onLevel: (CGFloat) -> Void = { _ in }

    /// Where to keep what the microphone hears, for learning a voice. Only while it is set.
    var tape: URL? { didSet { tapeFile = nil } }
    private var tapeFile: AVAudioFile?

    /// A recording to use instead of the microphone, to test with a real voice.
    var recording: URL?

    enum Problem: String, Error {
        case noPermission = "Microphone access is off for Claude Voice"
        case noFormat = "Speech recognition is not available on this Mac"
    }

    func start() async throws {
        if recording == nil {
            guard await AVCaptureDevice.requestAccess(for: .audio) else { throw Problem.noPermission }
        }
        if let download = try await AssetInventory.assetInstallationRequest(supporting: [transcriber, scout]) {
            try await download.downloadAndInstall()
        }
        format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber, scout])
        guard format != nil else { throw Problem.noFormat }
        for analyzer in analyzers {
            try await analyzer.setContext(Self.context(for: names))
            let (stream, continuation) = AsyncStream<AnalyzerInput>.makeStream()
            inputs.append(continuation)
            try await analyzer.start(inputSequence: stream)
        }
        isReady = true
        if let recording { try await MainActor.run { try replay(recording) } } else { try listen() }
        // Plugging in or connecting audio devices stops the engine, so start it again.
        NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in try? self?.listen() }
        Task { [scout, onEarly] in
            for try await result in scout.results {
                self.unheard = 0
                onEarly(String(result.text.characters), result.isFinal)
            }
        }
        for try await result in transcriber.results {
            unheard = 0
            onText(String(result.text.characters), words.rest(of: result.text), result.isFinal)
        }
    }

    /// Names it should expect to hear, such as your sessions.
    func expect(_ names: [String]) async {
        self.names = names
        guard isReady else { return }  // changing this while they start can leave them silent
        let context = Self.context(for: names)
        for analyzer in analyzers { try? await analyzer.setContext(context) }
    }

    static func context(for names: [String]) -> AnalysisContext {
        let context = AnalysisContext()
        context.contextualStrings[.general] = ["Claude", "Claude, send", "Claude, cancel"] + names
        return context
    }

    /// Lets go of the microphone while another app uses it. Do not turn on macOS voice processing here to
    /// remove music: it makes other apps' recordings 15 times quieter, and cuts them when it is released.
    var isPaused = false {
        didSet {
            guard isPaused != oldValue else { return }
            if isPaused {
                engine.stop()
                engine.inputNode.removeTap(onBus: 0)
            } else {
                try? listen()
            }
        }
    }

    private func listen() throws {
        guard let format, isReady, !isPaused, recording == nil else { return }
        let node = engine.inputNode
        node.removeTap(onBus: 0)
        let source = node.outputFormat(forBus: 0)
        guard source.sampleRate > 0, let converter = AVAudioConverter(from: source, to: format) else { return }
        words.expect(source)
        node.installTap(onBus: 0, bufferSize: 2048, format: source) { [weak self] buffer, _ in
            let level = Self.loudness(of: buffer)
            self?.onLevel(level)
            if level > 0.35 { self?.unheard += Double(buffer.frameLength) / source.sampleRate }
            self?.record(buffer)
            self?.words.hear(buffer)
            self?.gain.apply(to: buffer)
            if let converted = Self.convert(buffer, with: converter, to: format) {
                self?.inputs.forEach { $0.yield(AnalyzerInput(buffer: converted)) }
            }
        }
        engine.prepare()
        try engine.start()
    }

    private func record(_ buffer: AVAudioPCMBuffer) {
        guard let tape else { return }
        if tapeFile == nil { tapeFile = try? AVAudioFile(forWriting: tape, settings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: buffer.format.sampleRate, AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false,
        ], commonFormat: .pcmFormatFloat32, interleaved: false) }
        try? tapeFile?.write(from: buffer)
    }

    /// Plays a recording into the recognizers at normal speed, without any sound.
    private func replay(_ url: URL) throws {
        guard let format else { return }
        let file = try AVAudioFile(forReading: url)
        let source = file.processingFormat
        guard let converter = AVAudioConverter(from: source, to: format) else { return }
        words.expect(source)
        let size = AVAudioFrameCount(source.sampleRate / 20)
        var left = AVAudioFrameCount(file.length)
        Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] timer in
            guard let self, let buffer = AVAudioPCMBuffer(pcmFormat: source, frameCapacity: size) else { return }
            if left > 0, (try? file.read(into: buffer, frameCount: min(size, left))) != nil {
                left -= min(left, max(1, buffer.frameLength))
            } else {
                buffer.frameLength = size  // silence after the end
                buffer.floatChannelData?[0].update(repeating: 0, count: Int(size))
            }
            onLevel(Self.loudness(of: buffer))
            words.hear(buffer)
            gain.apply(to: buffer)
            if let converted = Self.convert(buffer, with: converter, to: format) {
                inputs.forEach { $0.yield(AnalyzerInput(buffer: converted)) }
            }
        }
    }

    static func convert(_ buffer: AVAudioPCMBuffer, with converter: AVAudioConverter,
                                to format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let ratio = format.sampleRate / buffer.format.sampleRate
        let size = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 32
        guard let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: size) else { return nil }
        var given = false
        converter.convert(to: output, error: nil) { _, status in
            status.pointee = given ? .noDataNow : .haveData
            defer { given = true }
            return given ? nil : buffer
        }
        return output.frameLength > 0 ? output : nil
    }

    /// 0 for silence, 1 for a loud voice.
    private static func loudness(of buffer: AVAudioPCMBuffer) -> CGFloat {
        guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return 0 }
        let count = Int(buffer.frameLength)
        let power = (0..<count).reduce(Float(0)) { $0 + samples[$1] * samples[$1] } / Float(count)
        return CGFloat(min(1, max(0, (10 * log10(power + 1e-9) + 50) / 35)))
    }
}
