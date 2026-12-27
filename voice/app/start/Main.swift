import AppKit
import ServiceManagement

@main
enum Main {
    @MainActor static func main() {
        if CommandLine.arguments.contains("--hook") { return HookServer.ask() }
        if let at = CommandLine.arguments.firstIndex(of: "--settings") { return HookServer.option(Array(CommandLine.arguments[(at + 1)...])) }
        if CommandLine.arguments.contains("--allowed") { return print(MacAccess.allCases.filter(\.isOn).map(\.rawValue).joined(separator: " ")) }
        if CommandLine.arguments.contains("--would-ask") {  // before a command of Claude, see Hands.noDetour
            let event = (try? JSONSerialization.jsonObject(with: FileHandle.standardInput.readDataToEndOfFile())) as? [String: Any]
            guard let app = Automation.unknown(in: (event?["tool_input"] as? [String: Any])?["command"] as? String ?? "") else { return }
            FileHandle.standardError.write(Data(Hands.wouldAsk(app).utf8))
            exit(2)
        }
        if CommandLine.arguments.contains("--open-files-list") { exit(FilesList.open() ? 0 : 1) }
        if CommandLine.arguments.contains("--start-at-login") { return Login.keep() }  // install.sh, when the app before had it on
        if CommandLine.arguments.contains("--give-back") {  // before it is removed
            let done = DispatchSemaphore(value: 0)
            Task.detached { _ = await ClaudeFolder.look(); done.signal() }
            _ = done.wait(timeout: .now() + 10)
            try? SMAppService.mainApp.unregister()
            Notifiers.set(quiet: false)
            return
        }
        keepLog()
        setvbuf(stdout, nil, _IOLBF, 0)
        signal(SIGPIPE, SIG_IGN)
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let controller = Controller()
        app.delegate = controller
        let end = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)  // so that Claude ends with the app
        signal(SIGTERM, SIG_IGN)
        end.setEventHandler { NSApp.terminate(nil) }
        end.resume()
        withExtendedLifetime((controller, end)) { app.run() }
    }

    /// Started by macOS, what it prints would go nowhere. A long log starts again.
    private static func keepLog() {
        var info = stat()
        guard fstat(STDOUT_FILENO, &info) == 0, info.st_mode & S_IFMT == S_IFCHR, isatty(STDOUT_FILENO) == 0 else { return }
        let path = Settings.folder.appendingPathComponent("log.txt").path
        try? FileManager.default.createDirectory(at: Settings.folder, withIntermediateDirectories: true)
        let isLong = stat(path, &info) == 0 && info.st_size > 5_000_000
        freopen(path, isLong ? "w" : "a", stdout)
        dup2(STDOUT_FILENO, STDERR_FILENO)
    }
}
