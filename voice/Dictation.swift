import AVFoundation
import Speech

/// Writes down speech, on this Mac only.
@MainActor
final class Dictation {
    private let transcriber = SpeechTranscriber(locale: Locale(identifier: "en-US"), transcriptionOptions: [],
                                                reportingOptions: [.volatileResults, .fastResults], attributeOptions: [])
    private lazy var analyzer = SpeechAnalyzer(modules: [transcriber])
    private var input: AsyncStream<AnalyzerInput>.Continuation?
    private var converter: AVAudioConverter?
    private var format: AVAudioFormat?
    private(set) var given = 0.0  // seconds of sound so far
    /// from and to: when it was said, in seconds of sound. It can still change until it is final.
    var onWords: (_ words: String, _ isFinal: Bool, _ from: Double, _ to: Double) -> Void = { _, _, _, _ in }

    func start(expecting: [String] = []) async throws {
        if let download = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) { try await download.downloadAndInstall() }
        format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber])
        let (stream, input) = AsyncStream<AnalyzerInput>.makeStream()
        self.input = input
        let context = AnalysisContext()
        context.contextualStrings[.general] = expecting
        try await analyzer.setContext(context)
        try await analyzer.start(inputSequence: stream)
        for try await result in transcriber.results {
            onWords(String(result.text.characters), result.isFinal, result.range.start.seconds, result.range.end.seconds)
        }
    }

    func hear(_ buffer: AVAudioPCMBuffer) {
        guard let format else { return }
        if converter?.inputFormat != buffer.format { converter = AVAudioConverter(from: buffer.format, to: format) }
        guard let converter, let converted = Microphone.convert(buffer, with: converter, to: format) else { return }
        given += Double(converted.frameLength) / format.sampleRate
        input?.yield(AnalyzerInput(buffer: converted))
    }

    /// Finishes what it was hearing, so that nothing of it is left for the next time.
    func finish() { Task { try? await analyzer.finalize(through: nil) } }
}
