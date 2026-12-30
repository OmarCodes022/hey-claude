import Foundation

/// The two things you can always say. They count only when they are all you say, so "stop the music" goes to Claude.
enum Command: Equatable {
    case dismiss  // leave me alone: ends the talking or the listening. Work goes on
    case takeBack  // the newest request was not meant, or not like that. Older work goes on
    case stop  // ends what he does right now
    case stopAll  // and all that goes on behind

    /// "Cancel, stop." is both, and then the strongest one counts.
    init?(_ text: String) {
        var found: [Command] = []
        for part in (Sounds.command(in: text) ?? text).split(whereSeparator: { ".,!?;".contains($0) }) {
            guard let one = Words.now.command(in: String(part)) else { return nil }
            if let one { found.append(one) }
        }
        guard !found.isEmpty else { return nil }
        self = [.stopAll, .stop, .takeBack].first(where: found.contains) ?? .dismiss
    }
}
