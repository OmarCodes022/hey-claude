import Foundation

/// The two things you can always say. They count only when they are all you say, so "stop the music" goes to Claude.
enum Command: Equatable {
    case dismiss  // leave me alone: ends the talking or the listening. Work goes on
    case stop  // ends everything, work too

    /// "Cancel, stop." is both, and then the stronger one counts.
    init?(_ text: String) {
        var found: [Command] = []
        for part in (Sounds.command(in: text) ?? text).lowercased().split(whereSeparator: { ".,!?;".contains($0) }) {
            let words = part.filter { $0.isLetter || $0 == " " }.split(separator: " ").map(String.init)
            let short = words.filter { !Words.now.fillers.contains($0) }.joined(separator: " "), whole = words.joined(separator: " ")
            if short.isEmpty { continue }
            if Words.now.stop.contains(short) || Words.now.stop.contains(whole) { found.append(.stop) }
            else if Words.now.dismiss.contains(short) || Words.now.dismiss.contains(whole) { found.append(.dismiss) }
            else { return nil }
        }
        guard !found.isEmpty else { return nil }
        self = found.contains(.stop) ? .stop : .dismiss
    }
}
