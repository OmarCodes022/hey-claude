import AVFoundation
import Speech

/// Listens for a plain yes or no. It can also speak with the Mac's own voice, for when the call cannot. All of it stays on
/// this Mac.
@MainActor
final class Listener: NSObject, AVSpeechSynthesizerDelegate {
    private nonisolated static let yes: Set = ["yes", "yeah", "yep", "yup", "sure", "okay", "ok", "fine", "allow", "allow it", "go ahead", "do it",
                                   "approve", "that's fine", "it's fine", "of course", "absolutely"]
    private nonisolated static let no: Set = ["no", "nope", "nah", "not", "don't", "dont", "never", "stop", "cancel", "deny", "refuse", "wait", "hold"]

    private let voice = AVSpeechSynthesizer()
    private let transcriber = SpeechTranscriber(locale: Locale(identifier: "en-US"), transcriptionOptions: [],
                                                reportingOptions: [.volatileResults, .fastResults], attributeOptions: [])
    private var given = 0.0, from = 0.0  // seconds of sound so far, and where this turn began
    private lazy var analyzer = SpeechAnalyzer(modules: [transcriber])
    private var input: AsyncStream<AnalyzerInput>.Continuation?
    private var converter: AVAudioConverter?
    private var format: AVAudioFormat?
    private var onAnswer: ((Bool) -> Void)?
    private(set) var isListening = false
    private var written = "", unsure = ""
    private var changedAt = Date.distantPast
    private var endsAt = 0.0  // the last word, in seconds of sound
    private var likeness: [(at: Double, value: Float)] = []  // to what other apps play
    var onPlayed: (String) -> Void = { _ in }  // an answer that came out of the speaker
    var isAsking: Bool { onAnswer != nil }
    var isSpeaking: Bool { voice.isSpeaking }

    func start() async throws {
        voice.delegate = self
        if let download = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) { try await download.downloadAndInstall() }
        format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber])
        let (stream, input) = AsyncStream<AnalyzerInput>.makeStream()
        self.input = input
        let context = AnalysisContext()
        context.contextualStrings[.general] = ["yes", "no", "go ahead", "not now"]
        try await analyzer.setContext(context)
        try await analyzer.start(inputSequence: stream)
        for try await result in transcriber.results where result.range.start.seconds >= from - 0.05 {  // older words are not for this
            endsAt = result.range.end.seconds
            hear(String(result.text.characters), isFinal: result.isFinal)
        }
    }

    func ask(_ question: String, then onAnswer: @escaping (Bool) -> Void) {
        self.onAnswer = onAnswer
        say(question)
    }

    /// Without asking: somebody else just did.
    func wait(for onAnswer: @escaping (Bool) -> Void) {
        self.onAnswer = onAnswer
        if !isListening { listen() }
    }

    private func listen() {
        (written, unsure, from, isListening, likeness) = ("", "", given, true, [])
        changedAt = .now
    }

    /// Finishes what it was hearing, so that nothing of it is left for the next time.
    private func rest() {
        isListening = false
        Task { try? await analyzer.finalize(through: nil) }
    }

    func say(_ text: String) {
        if isListening { rest() }
        voice.stopSpeaking(at: .immediate)
        let words = AVSpeechUtterance(string: text)
        words.voice = Self.best
        voice.speak(words)
    }

    func stop() {
        onAnswer = nil
        if isListening { rest() }
        voice.stopSpeaking(at: .immediate)
    }

    /// A man's voice, like the one of the call. Daniel is on every Mac.
    private static let best = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("en-") && $0.gender == .male && !$0.voiceTraits.contains(.isNoveltyVoice) }
        .max { ($0.name.hasPrefix("Daniel") ? 1 : 0, $0.quality.rawValue) < ($1.name.hasPrefix("Daniel") ? 1 : 0, $1.quality.rawValue) }

    /// Only after the question, or it would hear itself.
    nonisolated func speechSynthesizer(_: AVSpeechSynthesizer, didFinish _: AVSpeechUtterance) {
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.3))
            if isAsking, !isListening, !voice.isSpeaking { listen() }
        }
    }

    /// The sound of the microphone, at any time.
    func hear(_ buffer: AVAudioPCMBuffer, _ likeness: Float?) {
        guard isListening, let format else { return }
        if converter?.inputFormat != buffer.format { converter = AVAudioConverter(from: buffer.format, to: format) }
        guard let converter, let converted = Microphone.convert(buffer, with: converter, to: format) else { return }
        given += Double(converted.frameLength) / format.sampleRate
        if let likeness { self.likeness = self.likeness.suffix(100) + [(given, likeness)] }
        input?.yield(AnalyzerInput(buffer: converted))
    }

    private func hear(_ text: String, isFinal: Bool) {
        if isFinal { (written, unsure) = (written + text, "") } else { unsure = text }
        changedAt = .now
    }

    /// Call this often. The answer counts once nothing follows it, since "yes" can go on as "yes, but not that one".
    func check() {
        guard isListening, let onAnswer, -changedAt.timeIntervalSinceNow > 0.7, let answer = Self.meaning(of: written + unsure) else { return }
        if Playback.isSource(likeness.filter { (-0.5...0.05).contains($0.at - endsAt) }.map(\.value)) {
            onPlayed(written + unsure)
            rest()
            return listen()
        }
        stop()
        onAnswer(answer)
    }

    /// Only a short, plain answer counts. Anything longer may not be meant for this. A no wins wherever it is: "yeah, no" is
    /// not a yes, and a wrong no costs less than a wrong yes.
    nonisolated static func meaning(of text: String) -> Bool? {
        let words = text.lowercased().replacingOccurrences(of: "\u{2019}", with: "'").filter { $0.isLetter || $0 == " " || $0 == "'" }
            .split(separator: " ").map(String.init).filter { !["claude", "please", "um", "uh", "oh", "hey"].contains($0) }
        guard !words.isEmpty, words.count <= 5 else { return nil }
        let parts = [words.joined(separator: " "), words.prefix(3).joined(separator: " "), words.prefix(2).joined(separator: " "), words[0]]
        if words.contains(where: no.contains) { return false }
        return parts.contains(where: yes.contains) ? true : nil
    }
}
