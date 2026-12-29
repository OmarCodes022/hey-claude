import AppKit

/// The apps of this Mac by the names people say. "Chrome" is Google Chrome.
enum Programs {
    private static let makers = ["google", "microsoft", "adobe", "apple"]
    private static let folders = ["/Applications", "/System/Applications", "/System/Applications/Utilities", NSHomeDirectory() + "/Applications"]
    nonisolated(unsafe) private static var last: (at: Date, names: [String: String], paths: [String: URL]) = (.distantPast, [:], [:])
    static var names: [String: String] { look().names }
    /// The call writes a name as it sounds: "text edit", "Whats App", "one password". Only when no app has just that name.
    static func find(_ said: String, in names: [String: String]) -> String? {
        if let exact = names[said] { return exact }
        let short = joined(said)
        guard short.count > 3 else { return nil }
        let fits = Set(names.filter { joined($0.key) == short }.values)
        return fits.count == 1 ? fits.first : nil  // two apps that sound the same: Claude asks
    }
    private static let digits = ["one": "1", "two": "2", "three": "3", "four": "4", "five": "5", "six": "6", "seven": "7", "eight": "8", "nine": "9"]
    private static func joined(_ name: String) -> String { name.split(separator: " ").map { digits[String($0)] ?? String($0) }.joined() }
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
