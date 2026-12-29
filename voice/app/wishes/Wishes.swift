import Foundation

/// How people say these wishes, in one language. "*" is the music, "#" a number, "~" an app of this Mac.
struct Wishes {
    let music: [String], articles: [String], numbers: [String: Int]
    let before: [String], after: [String]  // says nothing by itself
    private let known: [String: Wish], levels: Set<String>, opens: [String]
    private let unclear: Set<String>, plain: Set<String>  // "the notes" are the app. "The preview" or "the documents" hardly are

    static let english = Wishes(.english), french = Wishes(.french)
    static var now: [Wishes] { Words.now.locale.hasPrefix("fr") ? [french, english] : [english] }

    struct Table {
        let music: [String], articles: [String], numbers: [String: Int], before: [String], after: [String]
        let says: [(Wish, [String])], levels: [String], opens: [String], unclear: [String], plain: [String]
    }

    init(_ t: Table) {
        (music, articles, numbers, opens) = (t.music, t.articles, t.numbers, t.opens)
        (before, after) = (t.before.sorted { $0.count > $1.count }, t.after.sorted { $0.count > $1.count })
        (levels, unclear, plain) = (Set(t.levels), Set(t.unclear), Set(t.plain))
        var known: [String: Wish] = [:]
        for (wish, phrases) in t.says {
            for phrase in phrases {
                guard phrase.contains("*") else { known[phrase] = wish; continue }
                for article in t.articles { for noun in t.music { known[phrase.replacingOccurrences(of: "*", with: article.isEmpty ? noun : "\(article) \(noun)")] = wish } }
            }
        }
        self.known = known
    }

    func find(_ said: String, _ apps: () -> [String: String]) -> Wish? {
        let text = bare(said)
        if let wish = known[text] { return wish }
        if let (level, part) = number(in: text), levels.contains(level), (0...100).contains(part) { return .volume(part) }
        for open in opens where text.hasPrefix(open + " ") {
            var name = String(text.dropFirst(open.count + 1)), isApp = true
            if let article = articles.first(where: { !$0.isEmpty && name.hasPrefix($0 + " ") }) { name = String(name.dropFirst(article.count + 1)); isApp = plain.contains(name) || name.hasSuffix(" app") }
            guard isApp else { continue }
            let names = apps()
            if let app = Programs.find(name, in: names) { return .open(app) }  // "Whats App" ends like "the Notes app"
            if name.hasSuffix(" app") { name = String(name.dropLast(4)) }
            if let app = Programs.find(name, in: names) { return .open(app) }
        }
        return nil
    }

    /// "Next one" is about the music only when music plays, and nothing else was talked about just now.
    static func isUnclear(_ text: String) -> Bool { now.contains { $0.unclear.contains($0.bare(Wish.plain(text))) } }

    /// Without "can you" and "please".
    private func bare(_ said: String) -> String {
        var text = said, last = ""
        while text != last {
            last = text
            for word in before where text.hasPrefix(word + " ") { text = String(text.dropFirst(word.count + 1)); break }
            for word in after where text.hasSuffix(" " + word) { text = String(text.dropLast(word.count + 1)); break }
        }
        return text
    }

    /// "volume to twenty five percent" is "volume to #" and 25.
    private func number(in text: String) -> (String, Int)? {
        var words = text.split(separator: " ").map(String.init)
        if ["percent", "cent"].contains(words.last) { words.removeLast(); if words.last == "pour" { words.removeLast() } }
        var value = 0, count = 0
        while let last = words.last, let part = Int(last) ?? numbers[last], count < 2, count == 0 || part >= 20 && value < 20 && Int(last) == nil { value += part; count += 1; words.removeLast() }
        if value == 100, ["a", "one"].contains(words.last) { words.removeLast() }
        return count > 0 ? ((words + ["#"]).joined(separator: " "), value) : nil
    }
}
