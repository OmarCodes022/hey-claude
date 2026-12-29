import Foundation

/// You spoke of a timer in a call, and it is not sure yet that it gets to Claude.
struct TimerWish {
    let text: String, firstAt: Double
    private(set) var saidAt: Double
    let date: Date  // when the first of them was said
    private let last: String
    var handedAt: Double?  // by the app
    var isBetween = false  // into other work
    var isDone = false  // Claude has dealt with it

    /// before: one that still waits. Both go on together.
    init(_ text: String, at now: Double, after before: TimerWish? = nil) {
        let waits = before?.handedAt == nil ? before : nil
        (self.text, last, saidAt) = ([waits?.text, text].compactMap { $0 }.joined(separator: " "), text, now)
        (firstAt, date) = (waits?.firstAt ?? now, waits?.date ?? Alarms.now() - 5)  // it is written down a moment after you said it
    }

    /// Claude was cut off before he had done it, so it goes on to the next one.
    mutating func again(at now: Double) { if handedAt != nil, !isDone { (handedAt, saidAt) = (nil, now) } }

    var isOne: Bool { saidAt == firstAt }
    /// Claude has got just these words from the call.
    func isIn(_ job: String) -> Bool { handedAt == nil && isOne && Self.plain(job).contains(Self.plain(last)) }
    private static func plain(_ text: String) -> String { text.lowercased().filter { $0.isLetter || $0.isNumber } }

    /// "Never mind" takes it back. "Quiet" does not: you may believe that it is set.
    static func isTakenBack(_ said: String) -> Bool {
        said.range(of: #"\b(cancel|never ?mind|forget (it|that)|annule[rz]?|laisse[rz]? tomber|oublie[rz]?)\b"#, options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// Whether a sentence may be about one, in English or French. It takes too many rather than too few, because Claude decides whether it is.
    static func isMeant(_ said: String) -> Bool {
        said.range(of: #"\b(timers?|alarms?|remind\w*|remember to|wake (me|us)|get me up|ping me|buzz me|nudge me|call me (at|in)|let me know|don.t (let me|forget)|make sure I|tell me (at|in|when)|count(ing)? ?down|minuteurs?|minuterie|alarmes?|rappel\w*|fais.moi (penser|signe)|r\x{E9}veil\w*|pr\x{E9}v(iens|enir|enez)|oubli\w*|compte \x{E0} rebours|seconde?s?|min|minutes?|hours?|heures?)\b"#, options: [.regularExpression, .caseInsensitive]) != nil
    }
}
