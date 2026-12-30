import Foundation

/// The words that mean something to the app itself, in one language. The short English ones always work too.
/// They are written here the way people write them: `plain` makes both sides comparable.
struct Words {
    let locale: String
    let yes: Set<String>, no: Set<String>, dismiss: Set<String>, takeBack: Set<String>, stop: Set<String>, stopAll: Set<String>
    let polite: Set<String>  // says nothing by itself: it may stand next to anything, and is not counted
    let fillers: Set<String>  // more of those, but only for commands
    let unclear: Set<String>  // all of it would be a yes, but people mean something else
    let expected: [String]  // for the dictation, when it waits for a yes or no
    private let known: (yes: Set<String>, no: Set<String>, dismiss: Set<String>, takeBack: Set<String>, stop: Set<String>, stopAll: Set<String>, polite: Set<String>, fillers: Set<String>, unclear: Set<String>)

    nonisolated(unsafe) static var now = english
    static let all: [(code: String, name: String, english: String, words: Words)] = [("en", "English", "English", english), ("fr", "Fran\u{E7}ais", "French", french)]
    /// As Claude calls it.
    static func name(_ code: String) -> String { all.first { $0.code == code }?.english ?? "English" }
    static func of(_ code: String) -> Words { all.first { $0.code == code }?.words ?? english }
    /// The code for the language of this Mac, or English when the app does not know it.
    static var ofMac: String { all.first { $0.code == MacNames.first }?.code ?? "en" }

    /// also: a language that works at the same time.
    init(locale: String, yes: Set<String>, no: Set<String>, dismiss: Set<String>, takeBack: Set<String>, stop: Set<String>, stopAll: Set<String>, polite: Set<String>, fillers: Set<String> = [],
         unclear: Set<String> = [], expected: [String], also other: Words? = nil) {
        func all(_ mine: Set<String>, _ others: Set<String>?) -> Set<String> { mine.union(others ?? []) }
        func plain(_ words: Set<String>) -> Set<String> { Set(words.map(Self.plain)) }
        (self.locale, self.expected, self.unclear) = (locale, expected, unclear)
        (self.yes, self.no, self.polite) = (all(yes, other?.yes), all(no, other?.no), all(polite, other?.polite))
        (self.dismiss, self.takeBack, self.fillers) = (all(dismiss, other?.dismiss), all(takeBack, other?.takeBack), all(fillers, other?.fillers))
        (self.stop, self.stopAll) = (all(stop, other?.stop), all(stopAll, other?.stopAll))
        known = (plain(self.yes), plain(self.no), plain(self.dismiss), plain(self.takeBack), plain(self.stop), plain(self.stopAll), plain(self.polite), plain(self.fillers), plain(unclear))
    }

    /// Small letters and single spaces, no apostrophes, hyphens or dots.
    static func plain(_ text: String) -> String {
        String(text.lowercased().compactMap { $0.isLetter ? $0 : $0.isWhitespace ? " " : nil }).split(separator: " ").joined(separator: " ")
    }

    static func isQuestion(_ text: String) -> Bool { text.contains("?") }

    // What was said

    private enum Part { case yes, no, polite, other }

    /// The longest phrase counts, so "no problem" is a yes although there is a no in it.
    private func parts(_ words: [String]) -> [Part] {
        var at = 0, parts: [Part] = []
        while at < words.count {
            var found = (length: 1, part: Part.other)
            for length in (1...6).reversed() where at + length <= words.count {
                let phrase = words[at..<at + length].joined(separator: " ")
                if known.no.contains(phrase) { found = (length, .no); break }
                if known.yes.contains(phrase) { found = (length, .yes); break }
                if known.polite.contains(phrase) { found = (length, .polite); break }
            }
            parts.append(found.part)
            at += found.length
        }
        return parts
    }

    /// Only a short, plain answer counts. A no wins wherever it is, and every word has to be part of a yes: "okay, let me think" is none.
    /// "No, use the other app" is a no, and also something Claude should know.
    func saysMore(_ text: String) -> Bool { parts(Self.plain(text).split(separator: " ").map(String.init)).contains(.other) }

    func meaning(of text: String) -> Bool? {
        let plain = Self.plain(text), parts = parts(plain.split(separator: " ").map(String.init)).filter { $0 != .polite }
        guard !parts.isEmpty, parts.count <= 5 else { return nil }
        if parts.contains(.no) { return false }
        if Self.isQuestion(text) || known.unclear.contains(plain) || parts.contains(.other) { return nil }
        return true
    }

    /// One part of a sentence, between two dots or commas. nil: it is something else. .some(nil): it says nothing.
    func command(in part: String) -> Command?? {
        let whole = Self.plain(part)
        var words = whole.split(separator: " ").map(String.init), rest: [String] = []
        while !words.isEmpty {
            let length = (1...4).reversed().first { $0 <= words.count && (known.polite.contains(words[..<$0].joined(separator: " ")) || known.fillers.contains(words[..<$0].joined(separator: " "))) }
            if let length { words.removeFirst(length) } else { rest.append(words.removeFirst()) }
        }
        let short = rest.joined(separator: " ")
        let all: [(Set<String>, Command)] = [(known.stopAll, .stopAll), (known.stop, .stop), (known.takeBack, .takeBack), (known.dismiss, .dismiss)]
        for (words, command) in all where words.contains(whole) || words.contains(short) { return command }
        return short.isEmpty ? .some(nil) : nil
    }
}
