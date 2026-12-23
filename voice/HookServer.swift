import Foundation

/// The line between Claude Code's permission hook and this app: a socket that only this user can open.
final class HookServer {
    struct Problem: Error {}

    private static var path: String { Settings.folder.appendingPathComponent("voice.sock").path }
    private var next = 0
    private var open: [Int: (file: Int32, source: DispatchSourceRead)] = [:]
    private var door: DispatchSourceRead?
    var onAsk: (Int, [String: Any]) -> Void = { _, _ in }
    var onGone: (Int) -> Void = { _ in }

    func start() throws {
        guard Self.connected() == nil else { throw Problem() }  // it is already running
        unlink(Self.path)
        let file = socket(AF_UNIX, SOCK_STREAM, 0)
        guard Self.withAddress({ bind(file, $0, $1) }) == 0, chmod(Self.path, 0o600) == 0, listen(file, 32) == 0 else { throw Problem() }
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

    // The other end: Claude Code runs this app with --hook for each question

    static func ask() {
        guard let event = try? JSONSerialization.jsonObject(with: FileHandle.standardInput.readDataToEndOfFile()),
              let data = try? JSONSerialization.data(withJSONObject: event), let file = connected() else { return }
        let line = FileHandle(fileDescriptor: file)
        try? line.write(contentsOf: data + [10])
        guard let said = try? line.readToEnd(), !said.isEmpty else { return }
        let decision: [String: Any] = said == Data("yes".utf8) ? ["behavior": "allow"] : ["behavior": "deny", "message": "The user said no."]
        let answer = ["hookSpecificOutput": ["hookEventName": "PermissionRequest", "decision": decision] as [String: Any]]
        try? FileHandle.standardOutput.write(contentsOf: JSONSerialization.data(withJSONObject: answer))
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
