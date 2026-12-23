import AVFoundation
import Speech

/// Prints what each recognizer hears in a recording, as one line of JSON. Used to learn someone's voice.
enum Transcribe {
    static func run(_ path: String) async throws {
        let url = URL(fileURLWithPath: path)
        let locale = Locale(identifier: "en-US")
        let accurate = SpeechTranscriber(locale: locale, preset: .transcription)
        let quick = DictationTranscriber(locale: locale, contentHints: [.farField], transcriptionOptions: [],
                                         reportingOptions: [], attributeOptions: [])
        async let first = collect(accurate.results)
        async let second = collect(quick.results)
        for module in [accurate, quick] as [any SpeechModule] {
            let analyzer = SpeechAnalyzer(modules: [module])
            try await analyzer.setContext(Microphone.context(for: []))
            try await analyzer.start(inputAudioFile: AVAudioFile(forReading: url), finishAfterFile: true)
        }
        let heard = try await ["accurate": first, "quick": second]
        print(String(decoding: try JSONSerialization.data(withJSONObject: heard), as: UTF8.self))
    }

    private static func collect<Results: AsyncSequence>(_ results: Results) async throws -> String
    where Results.Element: SpeechModuleResult {
        var text = ""
        for try await result in results {
            if let result = result as? SpeechTranscriber.Result { text += String(result.text.characters) }
            if let result = result as? DictationTranscriber.Result { text += String(result.text.characters) }
        }
        return text
    }
}
