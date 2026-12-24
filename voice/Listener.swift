import AVFoundation

/// Listens for a plain yes or no. It can also speak with the Mac's own voice, for when the call cannot. All of it stays on
/// this Mac.
@MainActor
final class Listener: NSObject, AVSpeechSynthesizerDelegate {
    private let voice = AVSpeechSynthesizer()
    private var dictation = Dictation()
    private var from = 0.0  // where this turn began, in seconds of sound
    private var onAnswer: ((Bool) -> Void)?
    private(set) var isListening = false
    private var written = "", unsure = ""
    private var turn = 0, isMakingSure = false
    private var changedAt = Date.distantPast, caughtUpAt = Date.distantPast
    private var endsAt = 0.0  // the last word, in seconds of sound
    private var likeness: [(at: Double, value: Float)] = []  // to what other apps play
    var onPlayed: (String) -> Void = { _ in }  // an answer that came out of the speaker
    var isAsking: Bool { onAnswer != nil }
    var isSpeaking: Bool { voice.isSpeaking }

    func start() async throws {
        voice.delegate = self
        dictation.onWords = { _, _, _, _ in }  // one of another language, that is left behind
        dictation.close()
        dictation = Dictation(Words.now.locale)
        (isListening, onAnswer, from) = (false, nil, 0)
        dictation.onWords = { [weak self] words, isFinal, from, to in
            guard let self, from >= self.from - 0.05 else { return }  // older words are not for this
            endsAt = to
            hear(words, isFinal: isFinal)
        }
        try await dictation.start(expecting: Words.now.expected)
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
        (written, unsure, from, isListening, likeness) = ("", "", dictation.given, true, [])
        changedAt = .now
        (turn, isMakingSure) = (turn + 1, false)
    }

    private func rest() {
        isListening = false
        dictation.finish()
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
        guard isListening else { return }
        dictation.hear(buffer)
        if let likeness { self.likeness = self.likeness.suffix(100) + [(dictation.given, likeness)] }
    }

    private func hear(_ text: String, isFinal: Bool) {
        if isFinal { (written, unsure) = (written + text, "") } else { unsure = text }
        changedAt = .now
    }

    /// Call this often. The answer counts once nothing follows it, since "yes" can go on as "yes, but not that one".
    func check() {
        guard isListening, let onAnswer, !isMakingSure, -changedAt.timeIntervalSinceNow > 0.7 else { return }
        guard let answer = Self.meaning(of: written + unsure) else {
            if !unsure.isEmpty, caughtUpAt != changedAt {  // "yes, well" may go on with a no that is not written down yet
                caughtUpAt = changedAt
                Task { await dictation.catchUp() }
            }
            if !written.isEmpty, unsure.isEmpty, -changedAt.timeIntervalSinceNow > 1.5 { listen() }  // that was talk about something else, so the next words count anew
            return
        }
        if Playback.isSource(likeness.filter { (-0.5...0.05).contains($0.at - endsAt) }.map(\.value)) {
            onPlayed(written + unsure)
            rest()
            return listen()
        }
        if answer { return makeSure() }
        stop()
        onAnswer(answer)
    }

    /// A yes only counts if nothing was said after it that is not written down yet, as in "yes, actually, no".
    private func makeSure() {
        let words = Self.letters(of: written + unsure), turn = turn
        isMakingSure = true
        Task {
            await dictation.catchUp()
            try? await Task.sleep(for: .seconds(0.1))
            guard turn == self.turn, isListening, let onAnswer else { return }
            isMakingSure = false
            guard Self.letters(of: written + unsure) == words else { return }  // check() looks at the new words
            stop()
            onAnswer(true)
        }
    }

    private static func letters(of text: String) -> String { text.lowercased().filter(\.isLetter) }

    /// Only a short, plain answer counts. Anything longer may not be meant for this. A no wins wherever it is: "yeah, no" is
    /// not a yes, and a wrong no costs less than a wrong yes.
    nonisolated static func meaning(of text: String) -> Bool? {
        let words = text.lowercased().replacingOccurrences(of: "\u{2019}", with: "'").filter { $0.isLetter || $0 == " " || $0 == "'" }
            .split(separator: " ").map(String.init).filter { !["claude", "please", "um", "uh", "oh", "hey"].contains($0) }
        guard !words.isEmpty, words.count <= 5 else { return nil }
        if words.contains(where: Words.now.no.contains) { return false }
        if text.contains("?") { return nil }  // you ask something yourself
        // Every word has to be part of a yes: "okay, let me think" is none.
        var at = 0, isYes = false
        while at < words.count {
            if let length = (1...3).reversed().first(where: { at + $0 <= words.count && Words.now.yes.contains(words[at..<at + $0].joined(separator: " ")) }) { (at, isYes) = (at + length, true) }
            else if Words.now.polite.contains(words[at]) { at += 1 }
            else { return nil }
        }
        return isYes ? true : nil
    }
}
