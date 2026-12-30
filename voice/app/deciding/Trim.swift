import Foundation

/// In a call that has just begun, he adds "the full answer is in your chat" to nearly every result, whatever he is told (34 of 35 times, with seven wordings).
/// You cannot see that chat. So this part is neither shown nor heard: his words come with his first sound, and between two sentences he takes a breath.
struct Trim: Equatable {
    static let pace = 18.5  // letters a second, in the middle of 20 recordings: 14 to 21
    static let breath = 0.1  // seconds of quiet that end a sentence. There were 0.12 to 0.5
    private static let chat = #"\bin (your|the|our) (chat|conversation)\b(?! (with|of|about|named|called|from))"#

    /// What is worth hearing: how many letters come before it, and how many until it ends.
    struct Cut: Equatable { let from: Int, to: Int, words: String }

    static func cut(_ text: String) -> Cut? {
        guard has(text) else { return nil }
        var from = text.startIndex, to = text.endIndex
        let ends = text.indices.filter { at in ".!?".contains(text[at]) && (text.index(after: at) == text.endIndex || text[text.index(after: at)] == " ") }.map { text.index(after: $0) }
        // The last sentences, as long as they are only about the chat.
        for (last, end) in zip(ends.dropLast(), ends.dropFirst()).reversed() {
            let sentence = text[last..<end], lead = sentence.range(of: ", ", options: .backwards).map { sentence[..<$0.lowerBound] }
            guard has(sentence), lead.map(has) != false else { break }
            to = last
        }
        // "..., and the full answer is in your chat."
        if let comma = text[..<to].range(of: ", ", options: .backwards), has(text[comma.upperBound..<to]), !has(text[..<comma.lowerBound]) { to = comma.lowerBound }
        // "The answer is in your chat: ..." or "... in your chat. It says ..."
        let head = text[..<to].firstIndex(of: ":").map { text.index(after: $0) }.flatMap { has(text[..<$0]) ? $0 : nil } ?? ends.first.flatMap { $0 < to && has(text[..<$0]) ? $0 : nil }
        if let head { from = head }
        var words = text[from..<to].trimmingCharacters(in: .whitespaces)
        guard !words.isEmpty, !has(words) else { return nil }  // it is all one, so it stays as it is
        if from > text.startIndex, let says = words.range(of: #"^It says (that )?"#, options: [.regularExpression, .caseInsensitive]) { words.removeSubrange(says) }
        words = words.prefix(1).uppercased() + words.dropFirst() + (words.last.map { ".!?".contains($0) } == true ? "" : ".")
        return Cut(from: text.distance(from: text.startIndex, to: from), to: text.distance(from: text.startIndex, to: to), words: words)
    }
    private static func has(_ text: some StringProtocol) -> Bool { text.range(of: chat, options: [.regularExpression, .caseInsensitive]) != nil }

    // While he speaks

    private var expectedAt: Double?, cut: Cut?, total = 0
    private var began: Double?, loudest: Float = 0, quietSince: Double?, isHead = false, isTail = false
    var isOn: Bool { expectedAt != nil }
    /// What nobody hears.
    var isMuted: Bool { isHead || isTail }

    /// The app has asked him to tell a result. When that is about a chat itself, it all counts.
    mutating func expect(_ result: String, at now: Double) { self = Trim(); if result.range(of: "chat", options: .caseInsensitive) == nil { expectedAt = now } }

    /// His line. Gives back what to show instead, when something goes.
    mutating func take(_ text: String) -> String? {
        guard isOn, cut == nil, let new = Self.cut(text) else { return nil }
        (cut, total, isHead) = (new, text.count, new.from > 0)
        return new.words
    }

    /// Each piece of his voice, as it is played. loud: its loudest moment.
    mutating func hear(_ loud: Float, at now: Double) {
        guard isOn else { return }
        loudest = max(loudest, loud)
        let isQuiet = loud < loudest * 0.06
        if began == nil { if loud > 0.004 { began = now } else { return } }
        quietSince = isQuiet ? quietSince ?? now : nil
        guard let cut, let began, let quietSince, now - quietSince >= Self.breath || isHead else { return end(at: now) }
        let at = quietSince - began
        if isHead, at > Double(cut.from) / Self.pace * 0.72 { isHead = false }
        if !isHead, cut.to < total, at > Double(cut.to) / Self.pace * 0.8 { isTail = true }
    }

    /// When no breath comes where it should be, he is rather heard than not.
    private mutating func end(at now: Double) {
        if isHead, let cut, let began, now - began > Double(cut.from) / Self.pace * 1.5 { isHead = false }
    }

    /// He is done with it.
    mutating func over() { self = Trim() }
}
