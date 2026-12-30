import Foundation

/// What is needed to find a problem, without what was said and without paths. You see it before anybody else does.
enum Report {
    static func make(_ settings: Settings, claude: String) -> String {
        let log = (try? String(contentsOf: Settings.folder.appendingPathComponent("log.txt"), encoding: .utf8)) ?? ""
        let own = (try? JSONSerialization.data(withJSONObject: settings.harmless, options: [.prettyPrinted, .sortedKeys])).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
        return """
            Hey Claude \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"), \(ProcessInfo.processInfo.operatingSystemVersionString)
            Claude Code \(claude)

            \(shown("Settings: \(own)"))

            \(shown("The last things that happened, without what was said:"))
            \(clean(log))
            """
    }

    /// The page for a new issue in the browser, filled in as far as the app knows it. Nothing is sent before you press Submit there, and nothing you
    /// said or did is in it.
    static func issue(claude: String, version: String = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?", mac: String = ProcessInfo.processInfo.operatingSystemVersionString) -> URL {
        var page = URLComponents(string: "https://github.com/OmarCodes022/hey-claude/issues/new")!
        let text = """
            ### \(shown("What happened?"))


            ### \(shown("What did you expect?"))


            ### \(shown("How can it be seen again?"))
            1.\u{20}

            ### \(shown("Anything else?"))
            \(shown("A picture, or the report from Settings, Help, \"Something went wrong?\". It has nothing in it that you said."))


            ---
            Hey Claude \(version), macOS \(mac), Claude Code \(claude)
            """
        page.queryItems = [URLQueryItem(name: "labels", value: "bug"), URLQueryItem(name: "title", value: "Bug: "), URLQueryItem(name: "body", value: text)]
        // A plus means a space in such an address, and URLComponents leaves it as it is.
        page.percentEncodedQuery = page.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return page.url!
    }

    /// These say only what happened. Of every other line you see how it begins, and how long it is.
    private static let harmless = [
        "startCall", "hangUp", "openEars", "closeEars", "chime", "failed", "you talk", "pause", "paused", "name heard", "Claude talks", "captions", "got a job",
        "needs a click", "stopped", "clicked", "pressed (Dismiss|Stop|Yes|No|Show.*|Sign in|Open|Update)", "answer: (yes|no)", "like its name: .*", "like its name, but it was not: .*", "like its name, but a sound had just begun",
        "it was: (dismiss|stop)", "it heard itself", "it hears again", "listening again", "the Mac asks", "Claude did not tell it", "its result was not heard",
        "Claude does not ask, so only the pop-up does", "startCall to tell you something", "starts Claude again with the new settings", "shortcuts: .*",
        "learned the voice", "could not learn the voice", "already running", "The call did not start.*", "Claude Code is not signed in.*", "Signed in.*", "Finish it in your browser", "Claude Code keeps stopping.*", "the Mac is locked, so nobody can say yes", "unlocked, so Claude goes on", "it is ready again, so the call comes", "Claude is starting", "push to talk", "hands free", "let go", "its end got lost", "the key does not count any more", "says again what nobody heard", "No answer came.*", "opens the call in advance", "a short break of the call", "nobody is there", "a timer rings", "hands on what may be a timer",
        "sums up the long conversation", "the call comes back for the result", "pauses", "answered in words", "startCall to ask you", "Claude asks you again", "the plan is used up, but nobody waits", "you have just said yes to that", "puts the new version in its place", "(Version|Getting version|Updated to version) [0-9.]+.*", "The download .*", "It could not be put into Applications.*", "its own new folder, so nothing to ask", "You let go before it could hear you.*", "I did not get that.*", "Your Claude plan is used up.*", "I had to start again.*", "It is not allowed to (hear other apps|use your apps).*",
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
