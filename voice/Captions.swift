import AVFoundation

/// What Claude is saying right now. Its own text often only comes when it is done, for example after it looked something up.
@MainActor
final class Captions {
    private var dictation = Dictation()
    private var from = 0.0
    private var written = "", unsure = ""
    private var isOn = false
    var text: String { Self.end(of: all) }
    var all: String { (written + unsure).trimmingCharacters(in: .whitespaces) }

    func start() async throws {
        dictation.onWords = { _, _, _, _ in }  // one of another language, that is left behind
        dictation.close()
        dictation = Dictation(Words.now.locale)
        (from, isOn) = (0, false)
        dictation.onWords = { [weak self] words, isFinal, from, _ in
            guard let self, isOn, from >= self.from - 0.05 else { return }
            if isFinal { (written, unsure) = (written + words, "") } else { unsure = words }
        }
        try await dictation.start()
    }

    /// Call this when it starts to say something new.
    func begin() { (written, unsure, from, isOn) = ("", "", dictation.given, true) }

    func end() {
        guard isOn else { return }
        isOn = false
        dictation.finish()
    }

    func hear(_ sound: AVAudioPCMBuffer) { if isOn { dictation.hear(sound) } }

    /// The last words, because they are the ones you hear.
    nonisolated static func end(of text: String, longest: Int = 150) -> String {
        guard text.count > longest else { return text }
        let end = text.suffix(longest)
        return "\u{2026}" + (end.firstIndex(of: " ").map { end[$0...] } ?? end)
    }
}
