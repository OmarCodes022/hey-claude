import AppKit

@main
enum Main {
    @MainActor static func main() {
        if CommandLine.arguments.contains("--hook") { return HookServer.ask() }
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
}
