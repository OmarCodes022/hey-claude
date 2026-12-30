import Foundation

/// Follows what is said in the call and written by the session, in the file that Claude Code keeps of it.
final class Transcript {
    private static var folder: URL { ClaudeFolder.url.appendingPathComponent("projects") }

    private var id = ""
    private var file: FileHandle?
    private var rest = Data()
    private var timer: Timer?
    var onTalk: (_ byClaude: Bool, _ text: String) -> Void = { _, _ in }
    var onText: (String) -> Void = { _ in }
    var onTurn: () -> Void = {}
    var onLater: () -> Void = {}  // something that ran in the background has ended, and it goes on by itself
    var onLimit: (Phrase) -> Void = { _ in }  // your plan has nothing left for now, in the words of Claude Code
    var onSize: (Int) -> Void = { _ in }  // of the whole conversation, in tokens
    var onJob: (String) -> Void = { _ in }  // the voice handed something over to the session
    var onAside: (Aside) -> Void = { _ in }  // work moved behind or ended there, or a request got in while he was busy
    var onStep: (_ tool: String, _ input: [String: Any]) -> Void = { _, _ in }

    /// Only what is new from now on.
    func follow(_ id: String) {
        self.id = id
        rest = Data()
        file = Self.find(id)
        _ = try? file?.seekToEnd()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in self?.look() }
    }

    private static func find(_ id: String) -> FileHandle? {
        let projects = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return projects.lazy.compactMap { try? FileHandle(forReadingFrom: $0.appendingPathComponent("\(id).jsonl")) }.first
    }

    private var waits = 0

    private func look() {
        if file == nil {
            waits += 1
            guard waits % 5 == 0 else { return }  // the file comes with the first message
            file = Self.find(id)
        }
        guard let data = try? file?.readToEnd(), !data.isEmpty else { return }
        rest += data
        while let end = rest.firstIndex(of: 10) {
            read(rest[rest.startIndex..<end])
            rest = Data(rest[rest.index(after: end)...])
        }
    }

    /// "You've hit your 5-hour limit · resets 12am (Europe/Paris)", as one would say it.
    static func limit(_ text: String) -> Phrase? {
        guard text.range(of: #"^You['\x{2019}]ve hit your .*limit|^(Call ended\. )?Usage limit reached"#, options: .regularExpression) != nil else { return nil }
        guard let at = text.range(of: #"[Rr]esets [^(\u{B7}]+"#, options: .regularExpression) else { return "Your Claude plan is used up for now." }
        let time = text[at].dropFirst(7).trimmingCharacters(in: CharacterSet(charactersIn: " ."))
        let when = Phrase(said: time, french: french(time))
        return time.contains(" at ") ? "Your Claude plan is used up. It works again on \(when)." : "Your Claude plan is used up. It works again at \(when)."
    }
    /// "Dec 29 at 11am" is "29 décembre à 11:00". Anything else stays as it is.
    private static func french(_ time: String) -> String {
        guard let parts = time.wholeMatch(of: #/(?:([A-Z][a-z]{2})[a-z]* ([0-9]{1,2}),? at )?([0-9]{1,2})(?::([0-9]{2}))? ?([ap])m/#), let hour = Int(parts.3) else { return time }
        let clock = "\(hour % 12 + (parts.5 == "p" ? 12 : 0)):\(parts.4 ?? "00")", months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        guard let day = parts.2, let month = months.firstIndex(where: { $0 == parts.1 ?? "" }) else { return clock }
        return "\(day) \(["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre"][month]) à \(clock)"
    }

    private func read(_ line: Data) {
        guard let entry = try? JSONSerialization.jsonObject(with: line) as? [String: Any], entry["isSidechain"] as? Bool != true
        else { return }
        if let aside = Aside.read(entry) { onAside(aside) }
        if entry["subtype"] as? String == "voice_call_talk", let content = entry["content"] as? String {
            var said: [(byClaude: Bool, text: String)] = []
            for part in content.split(separator: "\n") {
                if part.hasPrefix("User (voice): ") { said.append((false, String(part.dropFirst(14)))) }
                else if part.hasPrefix("Claude (voice): ") { said.append((true, String(part.dropFirst(16)))) }
                else if !said.isEmpty { said[said.count - 1].text += " " + part }
            }
            said.forEach { onTalk($0.byClaude, $0.text) }
        } else if entry["subtype"] as? String == "informational", let limit = Self.limit(entry["content"] as? String ?? "") {
            onLimit(limit)  // a call was ended because of it
        } else if entry["subtype"] as? String == "turn_duration" {
            onTurn()
        } else if entry["type"] as? String == "user", entry["isCompactSummary"] as? Bool != true, let text = (entry["message"] as? [String: Any])?["content"] as? String {
            let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if text.hasPrefix("<task-notification") { onLater() } else if !text.hasPrefix("<") { onJob(text) }  // the rest are notes of Claude Code
        } else if entry["type"] as? String == "assistant",
                  let message = entry["message"] as? [String: Any], let blocks = message["content"] as? [[String: Any]] {
            let text = blocks.compactMap { $0["type"] as? String == "text" ? $0["text"] as? String : nil }.joined(separator: " ")
            guard message["model"] as? String != "<synthetic>" else {  // not said by Claude
                if let limit = Self.limit(text) { onLimit(limit) }
                return
            }
            for block in blocks where block["type"] as? String == "tool_use" { onStep(block["name"] as? String ?? "", block["input"] as? [String: Any] ?? [:]) }
            if !text.isEmpty { onText(text) }
            if let usage = message["usage"] as? [String: Any] {
                onSize(["input_tokens", "cache_read_input_tokens", "cache_creation_input_tokens"].reduce(0) { $0 + (usage[$1] as? Int ?? 0) })
            }
        }
    }
}
