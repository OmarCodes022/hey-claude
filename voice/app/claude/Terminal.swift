import Foundation

/// A program in a terminal that nobody has to see.
final class Terminal {
    static let rows = 40, columns = 150

    private(set) var grid = Grid(rows: rows, columns: columns)
    private var main: Int32 = -1
    private(set) var pid: pid_t = 0
    private var source: DispatchSourceRead?
    private var bytes: [UInt8] = []
    private var unsent: [UInt8] = [], isWaiting = false
    var onChange: () -> Void = {}
    var onEnd: () -> Void = {}

    /// Runs a command in the user's own shell, so it finds the same programs as in a terminal window.
    func run(_ command: String, in folder: String) -> Bool {
        var side: Int32 = -1
        var size = winsize(ws_row: UInt16(Self.rows), ws_col: UInt16(Self.columns), ws_xpixel: 0, ws_ypixel: 0)
        var name = [CChar](repeating: 0, count: 128)
        guard openpty(&main, &side, &name, nil, &size) == 0 else { return false }
        defer { close(side) }  // not before the program has it open, or the size is forgotten
        grid = Grid(rows: Self.rows, columns: Self.columns)
        _ = fcntl(main, F_SETFD, FD_CLOEXEC)
        _ = fcntl(main, F_SETFL, O_NONBLOCK)  // a program that does not read must not stop this one

        var files: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&files)
        posix_spawn_file_actions_addopen(&files, 0, name, O_RDWR, 0)  // the first one opened becomes its terminal
        posix_spawn_file_actions_adddup2(&files, 0, 1)
        posix_spawn_file_actions_adddup2(&files, 0, 2)
        posix_spawn_file_actions_addchdir_np(&files, folder)
        var attributes: posix_spawnattr_t?
        posix_spawnattr_init(&attributes)
        var usual = sigset_t()
        sigemptyset(&usual)
        [SIGTERM, SIGHUP, SIGINT, SIGPIPE].forEach { sigaddset(&usual, $0) }  // this app ignores some, and its child would too
        posix_spawnattr_setsigdefault(&attributes, &usual)
        posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_SETSID | POSIX_SPAWN_CLOEXEC_DEFAULT | POSIX_SPAWN_SETSIGDEF))
        defer { posix_spawn_file_actions_destroy(&files); posix_spawnattr_destroy(&attributes) }

        let shell = ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh"
        let arguments = Self.copies([shell, "-lic", "exec \(Self.inPlaces(#"exec "$0" "$@""#)) \(command)"]), environment = Self.copies(Self.environment())
        defer { (arguments + environment).forEach { free($0) } }
        guard posix_spawn(&pid, shell, &files, &attributes, arguments, environment) == 0 else {
            close(main)
            (pid, main) = (0, -1)
            return false
        }
        listen()
        return true
    }

    /// Runs a script after the user's own shell has set everything up, and also looks where Claude Code installs itself: not every shell knows those
    /// places. They come last, so what somebody uses today stays the one. A plain shell in between, because an alias would hide it, and theirs may be
    /// one with other words. The script may have no single quote.
    static func inPlaces(_ script: String) -> String { #"/bin/sh -c 'PATH="$PATH:$HOME/.local/bin:$HOME/.claude/local"; \#(script)'"# }

    /// Without what another Claude may have left there, if it started this app.
    private static func environment() -> [String] {
        var all = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("CLAUDE") && !$0.key.hasPrefix("ANTHROPIC") }
        all["TERM"] = "xterm-256color"
        // You hear and see this app already. So what somebody added to Claude Code to tell them that it is done can stay quiet here:
        // the first is for your own hooks to look at, the second is what a common one listens to.
        (all["CLAUDE_VOICE"], all["CLAUDE_NOTIFIER_DISABLE"]) = ("1", "1")
        // All work stays in the turn you asked for it. What ends later in the background, his voice tells as if somebody else had sent it.
        (all["CLAUDE_CODE_DISABLE_BACKGROUND_TASKS"], all["BASH_DEFAULT_TIMEOUT_MS"]) = ("1", "600000")
        all["LANG"] = all["LANG"] ?? "en_US.UTF-8"
        return all.map { "\($0.key)=\($0.value)" }
    }

    /// The way C wants a list of texts.
    private static func copies(_ texts: [String]) -> [UnsafeMutablePointer<CChar>?] {
        var all: [UnsafeMutablePointer<CChar>?] = texts.map { (text: String) in strdup(text) }
        all.append(nil)
        return all
    }

    func send(_ keys: String) {
        guard main >= 0 else { return }
        unsent += Array(keys.utf8)
        if !isWaiting { push() }
    }

    /// As much as the program takes, and the rest a moment later.
    private func push() {
        isWaiting = false
        guard main >= 0, !unsent.isEmpty else { return unsent = [] }
        let count = unsent.withUnsafeBytes { Darwin.write(main, $0.baseAddress, $0.count) }
        if count > 0 { unsent.removeFirst(count) } else if errno != EAGAIN, errno != EINTR { return unsent = [] }
        guard !unsent.isEmpty else { return }
        isWaiting = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self, main] in if let self, self.main == main { push() } }
    }

    /// waits: until it is really gone, because this app is about to be gone too.
    func stop(waits: Bool = false) {
        (unsent, isWaiting) = ([], false)
        source?.cancel()
        source = nil
        if pid > 0 {
            kill(pid, SIGHUP)
            kill(pid, SIGTERM)
            let end = { [pid, last = fcntl(main, F_DUPFD_CLOEXEC, 0)] in
                if !Self.isGone(pid, reading: last, for: 3) {  // it did not listen
                    kill(pid, SIGKILL)
                    _ = Self.isGone(pid, reading: last, for: 2)
                }
                close(last)
            }
            if waits { end() } else { DispatchQueue.global().async(execute: end) }
        }
        (pid, main) = (0, -1)
    }

    /// macOS only lets a program end once somebody has read the last it wrote, so without reading, both would wait forever.
    private static func isGone(_ pid: pid_t, reading file: Int32, for seconds: Double) -> Bool {
        var buffer = [UInt8](repeating: 0, count: 65_536)
        for _ in 0..<Int(seconds * 50) {
            for _ in 0..<64 where read(file, &buffer, buffer.count) <= 0 { break }
            if waitpid(pid, nil, WNOHANG) != 0 { return true }
            usleep(20_000)
        }
        return false
    }

    private func listen() {
        let file = main
        let source = DispatchSource.makeReadSource(fileDescriptor: file, queue: .main)
        source.setEventHandler { [weak self] in
            guard let self else { return }
            var buffer = [UInt8](repeating: 0, count: 65_536)
            let count = read(file, &buffer, buffer.count)
            if count < 0, errno == EAGAIN || errno == EINTR { return }
            guard count > 0 else { return self.ended() }
            self.bytes += buffer.prefix(count)
            self.grid.feed(self.takeText())
            self.onChange()
        }
        source.setCancelHandler { close(file) }
        self.source = source
        source.resume()
    }

    /// A letter can be cut in two between two reads.
    private func takeText() -> String {
        var end = bytes.count
        for back in 1...3 where back <= bytes.count {
            let byte = bytes[bytes.count - back]
            if byte & 0xC0 == 0x80 { continue }
            let length = byte >= 0xF0 ? 4 : byte >= 0xE0 ? 3 : byte >= 0xC0 ? 2 : 1
            if length > back { end = bytes.count - back }
            break
        }
        defer { bytes.removeFirst(end) }
        return String(decoding: bytes[..<end], as: UTF8.self)
    }

    private func ended() {
        guard source != nil else { return }
        stop()
        onEnd()
    }
}
