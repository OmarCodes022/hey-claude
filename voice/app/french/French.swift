import Foundation


/// All that the app shows or says itself, in French: the English sentence, and then the French one, with "{}" for each value. "{2}" is the second value, and
/// "|" stands between one and more of them. The app says "vous", and shows a time like macOS does: 19:55. The tests know when one is missing.
enum French {
    static let all = Dictionary([bubble, notes, questions, setup, permissions, learning, settings, window].flatMap { $0.map { ($0.key, printed($0.value)) } }) { first, _ in first }

    /// Written here as on a keyboard, and shown as in print: no line ever breaks before a colon or a question mark.
    static func printed(_ text: String) -> String {
        [("'", "\u{2019}"), (" :", "\u{A0}:"), (" ?", "\u{A0}?"), (" !", "\u{A0}!"), (" ;", "\u{A0};"), (" %", "\u{A0}%"), ("\u{AB} ", "\u{AB}\u{A0}"), (" \u{BB}", "\u{A0}\u{BB}")]
            .reduce(text) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
    }
}
