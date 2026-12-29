import Foundation

/// The line between Claude Code's permission hook and this app: a socket that only this user can open.
final class HookServer {
    enum Problem: Error { case running, folder }

    /// macOS takes only 103 letters for it. With a very long home folder it goes to the temporary folder of this user.
    private static var path: String {
        let usual = Settings.folder.appendingPathComponent("voice.sock").path
        guard usual.utf8.count > 103 else { return usual }
        var folder = [CChar](repeating: 0, count: 1_024)
        confstr(_CS_DARWIN_USER_TEMP_DIR, &folder, folder.count)
        return String(cString: folder) + "claude-voice.sock"
    }
    private var next = 0
    private var open: [Int: (file: Int32, source: DispatchSourceRead)] = [:]
    private var door: DispatchSourceRead?
    var onAsk: (Int, [String: Any]) -> Void = { _, _ in }
    var onGone: (Int) -> Void = { _ in }

    func start() throws {
        guard Self.connected() == nil else { throw Problem.running }  // it is already running
        unlink(Self.path)
        let file = socket(AF_UNIX, SOCK_STREAM, 0)
        guard Self.withAddress({ bind(file, $0, $1) }) == 0, chmod(Self.path, 0o600) == 0, listen(file, 32) == 0 else { throw Problem.folder }
        let door = DispatchSource.makeReadSource(fileDescriptor: file, queue: .main)
        door.setEventHandler { [weak self] in self?.accept(from: file) }
        door.resume()
        self.door = door
    }

    /// nil closes the line without an answer, and Claude Code then asks on its screen.
    func answer(_ id: Int, _ yes: Bool?) {
        guard let line = open.removeValue(forKey: id) else { return }
        if let yes { _ = Darwin.write(line.file, yes ? "yes" : "no", yes ? 3 : 2) }
        line.source.cancel()
    }

    /// The same with words, for a setting.
    func answer(_ id: Int, _ text: String) {
        guard let line = open.removeValue(forKey: id) else { return }
        try? FileHandle(fileDescriptor: line.file).write(contentsOf: Data(text.utf8))
        line.source.cancel()
    }

    private func accept(from door: Int32) {
        let file = Darwin.accept(door, nil, nil)
        guard file >= 0 else { return }
        next += 1
        let id = next
        var data = Data()
        var isAsked = false
        let source = DispatchSource.makeReadSource(fileDescriptor: file, queue: .main)
        source.setEventHandler { [weak self] in
            var buffer = [UInt8](repeating: 0, count: 65_536)
            let count = read(file, &buffer, buffer.count)
            if count <= 0 {
                if self?.open.removeValue(forKey: id) != nil { source.cancel(); self?.onGone(id) }  // answered on the screen
                return
            }
            data += buffer.prefix(count)
            guard !isAsked, data.last == 10, let event = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
            isAsked = true
            self?.onAsk(id, event)
        }
        source.setCancelHandler { close(file) }
        open[id] = (file, source)
        source.resume()
    }

    /// The answer while nobody may give one. Claude says it itself then, because the question would only wait without a word.
    static let locked = "locked", words = "words:"
    private static func inWords(_ text: String) -> String {
        "The user answered your question in their own words instead of yes or no: \"\(text)\". Go by that. If it still needs the same step, ask for it again. If they asked you something, answer first."
    }
    private static let whyLocked = "Nobody could answer: the user's Mac is locked, and then a yes does not count. This is not a no. Do not try another way. "
        + "Stop here, and tell them in one or two sentences what you need a yes for, that their Mac is locked, and that you go on once it is unlocked."

    // The other end: Claude Code runs this app with --hook for each question

    static func ask() {
        guard let event = try? JSONSerialization.jsonObject(with: FileHandle.standardInput.readDataToEndOfFile()),
              let data = try? JSONSerialization.data(withJSONObject: event), let file = connected() else { return }
        let line = FileHandle(fileDescriptor: file)
        try? line.write(contentsOf: data + [10])
        guard let said = try? line.readToEnd(), !said.isEmpty else { return }
        let text = String(decoding: said, as: UTF8.self)
        if (event as? [String: Any])?["prompt"] != nil {
            let more = ["hookSpecificOutput": ["hookEventName": "UserPromptSubmit", "additionalContext": text]]
            try? FileHandle.standardOutput.write(contentsOf: JSONSerialization.data(withJSONObject: more))
            return
        }
        let decision: [String: Any] = said == Data("yes".utf8) ? ["behavior": "allow"] : ["behavior": "deny", "message": said == Data(locked.utf8) ? whyLocked : text.hasPrefix(words) ? inWords(String(text.dropFirst(words.count))) : "The user said no."]
        let answer = ["hookSpecificOutput": ["hookEventName": "PermissionRequest", "decision": decision] as [String: Any]]
        try? FileHandle.standardOutput.write(contentsOf: JSONSerialization.data(withJSONObject: answer))
    }

    /// Claude runs this app with --settings to see or change one. What follows is the name and the value.
    static func option(_ words: [String]) {
        print(reply(words) ?? "Hey Claude is not running.")
    }

    /// What the app that runs says to it, or nothing when none does.
    static func reply(_ words: [String]) -> String? {
        guard let file = connected(), let data = try? JSONSerialization.data(withJSONObject: ["option": words]) else { return nil }
        let line = FileHandle(fileDescriptor: file)
        var patience = timeval(tv_sec: words.count > 1 ? 0 : 5, tv_usec: 0)  // 0: as long as it takes, because you may have to say yes
        setsockopt(file, SOL_SOCKET, SO_RCVTIMEO, &patience, socklen_t(MemoryLayout<timeval>.size))
        try? line.write(contentsOf: data + [10])
        return String(decoding: (try? line.readToEnd()) ?? Data(), as: UTF8.self)
    }

    private static func connected() -> Int32? {
        let file = socket(AF_UNIX, SOCK_STREAM, 0)
        if withAddress({ connect(file, $0, $1) }) == 0 { return file }
        close(file)
        return nil
    }

    private static func withAddress(_ body: (UnsafePointer<sockaddr>, socklen_t) -> Int32) -> Int32 {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address.sun_path) { space in
            for (index, byte) in path.utf8.prefix(space.count - 1).enumerated() { space[index] = byte }
        }
        return withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { body($0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
    }
}
