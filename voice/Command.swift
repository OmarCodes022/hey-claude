import Foundation

/// The two things you can always say. They count only when they are all you say, so "stop the music" goes to Claude.
enum Command: Equatable {
    case dismiss  // leave me alone: ends the talking or the listening. Work goes on
    case stop  // ends everything, work too

    private static let dismisses: Set = ["cancel", "dismiss", "never mind", "nevermind", "forget it", "quiet", "be quiet", "shut up", "shush", "hush",
                                         "stop talking", "stop listening", "not you", "wasnt talking to you", "i wasnt talking to you", "thats all"]
    private static let stops: Set = ["stop", "stop it", "stop that", "stop everything", "stop working", "stop all", "stop the job", "stop the work",
                                     "cancel everything", "cancel the job", "abort"]
    private static let fillers: Set = ["claude", "hey", "please", "okay", "ok", "um", "uh", "oh", "no", "yeah", "just", "now", "the", "fuck"]

    /// "Cancel, stop." is both, and then the stronger one counts.
    init?(_ text: String) {
        var found: [Command] = []
        for part in text.lowercased().split(whereSeparator: { ".,!?;".contains($0) }) {
            let words = part.filter { $0.isLetter || $0 == " " }.split(separator: " ").map(String.init)
            let short = words.filter { !Self.fillers.contains($0) }.joined(separator: " "), whole = words.joined(separator: " ")
            if short.isEmpty { continue }
            if Self.stops.contains(short) || Self.stops.contains(whole) { found.append(.stop) }
            else if Self.dismisses.contains(short) || Self.dismisses.contains(whole) { found.append(.dismiss) }
            else { return nil }
        }
        guard !found.isEmpty else { return nil }
        self = found.contains(.stop) ? .stop : .dismiss
    }
}
