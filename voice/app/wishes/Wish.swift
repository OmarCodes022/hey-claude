import Foundation

/// The few wishes that mean the same on every Mac, whatever app is used. The Mac does them at once, without asking Claude.
/// A whole sentence or nothing: anything that is not in the list goes to Claude, as always.
enum Wish: Equatable {
    case pause, play, next, louder, quieter, mute, unmute, volume(Int), open(String)

    init?(_ text: String, apps: @autoclosure () -> [String: String] = Programs.names) {
        let said = Self.plain(text)
        guard said.count < 80, !said.isEmpty else { return nil }
        for words in Wishes.now { if let wish = words.find(said, apps) { self = wish; return } }
        return nil
    }

    private static let fillers: Set = ["um", "uh", "euh"]

    /// Small letters without accents, digits, and single spaces.
    static func plain(_ text: String) -> String {
        let small = text.lowercased().folding(options: .diacriticInsensitive, locale: nil).replacingOccurrences(of: "%", with: " percent")
        return String(small.map { $0.isLetter || $0.isNumber ? $0 : " " }).split(separator: " ").map(String.init).filter { !fillers.contains($0) }.joined(separator: " ")
    }

    /// You want to hear what comes of it.
    var isToHear: Bool { switch self { case .pause, .mute, .open: false; default: true } }

    /// For the pop-up, and for Claude.
    var done: String { shown(words) }
    var words: Phrase {
        switch self {
        case .pause: "Paused"
        case .play: "Playing"
        case .next: "Next one"
        case .louder: "Louder"
        case .quieter: "Quieter"
        case .mute: "Sound off"
        case .unmute: "Sound on"
        case .volume(let part): "Volume \(part)%"
        case .open(let app): "\(app) is open"
        }
    }
}
