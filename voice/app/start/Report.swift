import Foundation

/// What is needed to find a problem, without what was said and without paths. You see it before anybody else does.
enum Report {
    static func make(_ settings: Settings, claude: String) -> String {
        let log = (try? String(contentsOf: Settings.folder.appendingPathComponent("log.txt"), encoding: .utf8)) ?? ""
        let own = (try? JSONSerialization.data(withJSONObject: settings.harmless, options: [.prettyPrinted, .sortedKeys])).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
        return """
            Hey Claude \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"), \(ProcessInfo.processInfo.operatingSystemVersionString)
            Claude Code \(claude)

            Settings: \(own)

            The last things that happened, without what was said:
            \(clean(log))
            """
    }

    /// These say only what happened. Of every other line you see how it begins, and how long it is.
    private static let harmless = [
        "startCall", "hangUp", "openEars", "closeEars", "chime", "failed", "you talk", "pause", "paused", "name heard", "Claude talks", "captions", "got a job",
        "needs a click", "stopped", "clicked", "pressed (Dismiss|Stop|Yes|No|Show.*)", "answer: (yes|no)", "like its name: .*", "like its name, but it was not: .*",
        "it was: (dismiss|stop)", "it heard itself", "it hears again", "listening again", "the Mac asks", "Claude did not tell it", "its result was not heard",
        "Claude does not ask, so only the pop-up does", "startCall to tell you something", "starts Claude again with the new settings", "shortcuts: .*",
        "learned the voice", "could not learn the voice", "already running", "The call did not start.*", "Claude Code keeps stopping.*", "the Mac is locked, so nobody can say yes", "unlocked, so Claude goes on", "it is ready again, so the call comes", "Claude is starting", "push to talk", "hands free", "let go", "its end got lost", "the key does not count any more", "opens the call in advance", "a short break of the call", "nobody is there",
        "sums up the long conversation", "the call comes back for the result", "pauses", "answered in words", "startCall to ask you", "Claude asks you again", "the plan is used up, but nobody waits", "you have just said yes to that", "You let go before it could hear you.*", "I did not get that.*", "Your Claude plan is used up.*", "I had to start again.*",
    ].joined(separator: "|")
    private static let begins = ["You", "Claude", "the Mac says", "asks", "asks Claude to say", "not from you", "not written by the call", "microphone is used by",
                                 "captions are off", "spoken answers are off", "own words are off"]

    /// Only lines that begin with a time, because the others belong to something that was said.
    static func clean(_ log: String, last: Int = 150) -> String {
        log.split(separator: "\n").suffix(last * 4).compactMap { line -> String? in
            guard let time = line.range(of: #"^\d{1,2}:\d{2}:\d{2}([ \u{202F}][AP]M)? "#, options: .regularExpression) else { return nil }
            let what = line[time.upperBound...], count = what.split(separator: " ").count
            if what.range(of: "^(\(harmless))$", options: .regularExpression) != nil { return String(line) }
            let start = begins.filter { what.hasPrefix($0 + ": ") || what.hasPrefix($0 + " [") }.max { $0.count < $1.count }
            return line[time] + (start.map { "\($0): (\(count - $0.split(separator: " ").count) words)" } ?? "(something else, \(count) words)")
        }.suffix(last).joined(separator: "\n")
    }
}
