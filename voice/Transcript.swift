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
    var onJob: (String) -> Void = { _ in }  // the voice handed something over to the session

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

    private func read(_ line: Data) {
        guard let entry = try? JSONSerialization.jsonObject(with: line) as? [String: Any], entry["isSidechain"] as? Bool != true
        else { return }
        if entry["subtype"] as? String == "voice_call_talk", let content = entry["content"] as? String {
            var said: [(byClaude: Bool, text: String)] = []
            for part in content.split(separator: "\n") {
                if part.hasPrefix("User (voice): ") { said.append((false, String(part.dropFirst(14)))) }
                else if part.hasPrefix("Claude (voice): ") { said.append((true, String(part.dropFirst(16)))) }
                else if !said.isEmpty { said[said.count - 1].text += " " + part }
            }
            said.forEach { onTalk($0.byClaude, $0.text) }
        } else if entry["subtype"] as? String == "turn_duration" {
            onTurn()
        } else if entry["type"] as? String == "user", let text = (entry["message"] as? [String: Any])?["content"] as? String {
            if !text.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("<") { onJob(text) }  // the rest are notes of Claude Code
        } else if entry["type"] as? String == "assistant",
                  let message = entry["message"] as? [String: Any], message["model"] as? String != "<synthetic>",  // not said by Claude
                  let blocks = message["content"] as? [[String: Any]] {
            let text = blocks.compactMap { $0["type"] as? String == "text" ? $0["text"] as? String : nil }.joined(separator: " ")
            if !text.isEmpty { onText(text) }
        }
    }
}
