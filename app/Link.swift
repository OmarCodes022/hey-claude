import Foundation

/// The connection to the Python side: one JSON object per line, both ways.
final class Link {
    private let handle: FileHandle
    private let writing = DispatchQueue(label: "link")

    init?(path: String) {
        let descriptor = socket(AF_UNIX, SOCK_STREAM, 0)
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        guard path.utf8.count < MemoryLayout.size(ofValue: address.sun_path) else { return nil }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: path.utf8) }
        let size = socklen_t(MemoryLayout<sockaddr_un>.size)
        let connected = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(descriptor, $0, size) }
        }
        guard connected == 0 else { return nil }
        signal(SIGPIPE, SIG_IGN)
        handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
    }

    func send(_ message: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: message) else { return }
        writing.async { try? self.handle.write(contentsOf: data + Data("\n".utf8)) }
    }

    /// Calls `receive` on the main thread for each message, and `closed` when the other side is gone.
    func read(_ receive: @escaping ([String: Any]) -> Void, closed: @escaping () -> Void) {
        Task.detached {
            do {
                for try await line in self.handle.bytes.lines {
                    guard let message = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any]
                    else { continue }
                    await MainActor.run { receive(message) }
                }
            } catch {}
            await MainActor.run { closed() }
        }
    }
}
