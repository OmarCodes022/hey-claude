import Foundation

/// A short word can come back from the call in the letters of another language: "Cancel" once came as Arabic. Then only its
/// sound tells what it was.
enum Sounds {
    private static let known = Dictionary(["cancel", "cancel everything", "dismiss", "shut up", "never mind", "forget it", "be quiet", "stop", "stop it",
                                           "stop that", "stop everything", "stop talking", "stop listening", "stop working"].map { (sound(of: $0), $0) }) { first, _ in first }
    private static let fillers: Set = [sound(of: "claude"), sound(of: "please")]

    /// The command that this is in other letters. Nothing for words in our own letters, which say it themselves.
    static func command(in text: String) -> String? {
        guard text.contains(where: \.isLetter), text.range(of: #"\p{Latin}"#, options: .regularExpression) == nil,
              let latin = text.applyingTransform(.toLatin, reverse: false) else { return nil }
        let words = latin.split { !$0.isLetter && !$0.unicodeScalars.allSatisfy(\.properties.isDiacritic) }.map { sound(of: String($0)) }
        return known[words.filter { !fillers.contains($0) }.joined()]
    }

    /// Only the consonants, and one letter for those that many languages do not tell apart.
    private static func sound(of text: String) -> String {
        var sound = text.lowercased()
        for (from, to) in [("\u{161}", "$"), ("\u{15B}", "$")] { sound = sound.replacingOccurrences(of: from, with: to) }
        sound = sound.folding(options: .diacriticInsensitive, locale: nil)
        for (from, to) in [("sh", "$"), ("ce", "s"), ("ck", "k"), ("c", "k"), ("q", "k"), ("p", "b"), ("v", "f"), ("z", "s"), ("r", "l")] {
            sound = sound.replacingOccurrences(of: from, with: to)
        }
        return sound.filter { "$bdfgjklmnst".contains($0) }.reduce(into: "") { if $0.last != $1 { $0.append($1) } }
    }
}
