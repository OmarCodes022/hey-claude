import AVFoundation

/// Writes down what you say to Claude as well, on this Mac. The call can take a short word for another language: "Cancel" once
/// came back as a place in Japan. This one knows which language you speak, and which words mean something.
@MainActor
final class Overheard {
    private var dictation = Dictation()
    private var from = 0.0
    private var written = "", unsure = ""
    private var isOn = false
    private var openedAt = Date.distantPast
    var saidAt = Date.distantPast  // when the call last wrote down words of yours
    var onLost: (String) -> Void = { _ in }  // it heard words, and the call wrote none
    var words: String { written + unsure }

    func start() async throws {
        dictation.onWords = { _, _, _, _ in }  // one of another language, that is left behind
        dictation.close()
        dictation = Dictation(Words.now.locale)
        (from, isOn) = (0, false)
        dictation.onWords = { [weak self] words, isFinal, from, _ in
            guard let self, from >= self.from - 0.05 else { return }
            if isFinal { (written, unsure) = (written + words, "") } else { unsure = words }
        }
        try await dictation.start(expecting: Array(Words.now.dismiss.union(Words.now.takeBack).union(Words.now.stop)))
    }

    /// While the call may hear you.
    func listen(_ isOpen: Bool) {
        guard isOpen != isOn else { return }
        isOn = isOpen
        if isOpen { openedAt = .now; return begin() }
        dictation.finish()
        Task { [openedAt] in
            try? await Task.sleep(for: .seconds(2))  // the words of the call can come a bit later
            if openedAt == self.openedAt, saidAt < openedAt, words.split(separator: " ").count > 1 { onLost(words) }
        }
    }

    /// What comes now is something new.
    func begin() { (written, unsure, from) = ("", "", dictation.given) }

    func hear(_ sound: AVAudioPCMBuffer) { if isOn { dictation.hear(sound) } }

    /// The call is right about whole sentences. Only when it wrote a word or two, or letters you do not use, is this one asked.
    static func isDoubtful(_ text: String) -> Bool {
        text.range(of: #"\p{Latin}"#, options: .regularExpression) == nil || text.split(separator: " ").count <= 3
    }

    /// A single word is only written down once it is told that nothing follows.
    func command() async -> Command? {
        await dictation.catchUp()
        try? await Task.sleep(for: .seconds(0.1))
        defer { begin() }
        return Command(words)
    }
}
