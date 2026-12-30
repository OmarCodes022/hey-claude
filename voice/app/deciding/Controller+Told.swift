import Foundation

/// What the app itself has to say. A note is kept in English, like the log, because other code looks at it. Only what you see of it is in your language.
extension Controller {
    func tell(_ words: Phrase, more: Popup.Button? = nil, until isOver: (() -> Bool)? = nil) {
        if told.count > 100 { told = told.filter { [note, covered?.note, deafness].contains($0.key) } }
        told[words.english] = words
        tell(said: words.english, more: more, until: isOver)
    }

    /// Words of Claude come with "said:", and have no entry, so they stay as they are.
    var shownNote: String? { note.map { told[$0]?.text ?? $0 } }
}
