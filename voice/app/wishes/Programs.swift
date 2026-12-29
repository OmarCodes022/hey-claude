import AppKit

/// The apps of this Mac by the names people say. "Chrome" is Google Chrome.
enum Programs {
    private static let makers = ["google", "microsoft", "adobe", "apple"]
    private static let folders = ["/Applications", "/System/Applications", "/System/Applications/Utilities", NSHomeDirectory() + "/Applications"]
    nonisolated(unsafe) private static var last: (at: Date, names: [String: String], paths: [String: URL]) = (.distantPast, [:], [:])
    static var names: [String: String] { look().names }
    static func url(_ name: String) -> URL? { look().paths[name] }

    /// Looked up again when it is older than ten minutes: it takes some milliseconds.
    private static func look() -> (at: Date, names: [String: String], paths: [String: URL]) {
        if -last.at.timeIntervalSinceNow > 600 { let (names, paths) = read(folders); last = (.now, names, paths) }
        return last
    }
    static func read(_ folders: [String]) -> (names: [String: String], paths: [String: URL]) {
        var names: [String: String] = [:], paths: [String: URL] = [:], short: [String: [String]] = [:]
        for folder in folders {
            for file in (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? [] where file.hasSuffix(".app") {
                let name = String(file.dropLast(4)), said = Wish.plain(name), words = said.split(separator: " ")
                guard paths[name] == nil else { continue }  // the first folder counts, so that nothing at home takes the place of a real one
                paths[name] = URL(fileURLWithPath: folder + "/" + file)
                let shown = Wish.plain(FileManager.default.displayName(atPath: folder + "/" + file).replacingOccurrences(of: ".app", with: ""))  // "Calendrier"
                for one in [said, shown] where names[one] == nil { names[one] = name }
                if let first = words.first, words.count > 1, makers.contains(String(first)) { short[words.dropFirst().joined(separator: " "), default: []].append(name) }
            }
        }
        for (said, all) in short where all.count == 1 && names[said] == nil { names[said] = all[0] }
        return (names, paths)
    }
}
