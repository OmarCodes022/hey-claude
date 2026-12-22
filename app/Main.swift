import AppKit
import SwiftUI

@main
enum Main {
    @MainActor static func main() {
        let arguments = CommandLine.arguments
        if arguments.count == 3, arguments[1] == "--snapshot" { return snapshot(into: arguments[2]) }
        if arguments.count == 3, arguments[1] == "--transcribe" {
            Task.detached {
                do { try await Transcribe.run(arguments[2]) } catch { print(error); exit(1) }
                exit(0)
            }
            dispatchMain()
        }
        guard [2, 3].contains(arguments.count), let link = Link(path: arguments[1]) else {
            fatalError("usage: ClaudeVoice <socket> [recording]")
        }
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let controller = Controller(link: link, recording: arguments.count == 3 ? arguments[2] : nil)
        controller.start()
        withExtendedLifetime(controller) { app.run() }
    }

    /// Draws each state to a picture, to check the design without a microphone.
    @MainActor static func snapshot(into folder: String) {
        let states = [("listening", ""), ("listening", "tell the Iconik one to fix the failing tests and then"),
                      ("thinking", ""), ("speaking", "Tests pass. One file still needs your decision."),
                      ("asking", "Iconik MCP wants to run this command: git push origin main. Allow it?"),
                      ("cancelled", "")]
        for (index, (state, text)) in states.enumerated() {
            let renderer = ImageRenderer(content: Pill(state: state, text: text, level: 0.6, time: 1.3).padding(30))
            renderer.scale = 2
            guard let image = renderer.cgImage else { continue }
            let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
            try? data?.write(to: URL(fileURLWithPath: "\(folder)/\(index)-\(state).png"))
        }
    }
}

@MainActor
final class Controller {
    private let link: Link
    private let model = OverlayModel()
    private let microphone = Microphone()
    private lazy var panel = OverlayPanel(model: model)
    private let ducker = Ducker()
    private lazy var keys = HotKeys { [link] key in link.send(["key": "\(key)"]) }
    private lazy var menuBar = MenuBar { [link] in link.send(["key": "listen"]) }
    private var flashing: Task<Void, Never>?
    private var hiding: Task<Void, Never>?
    private var latest = ("idle", "")
    private var lastRecording = Date.distantPast

    init(link: Link, recording: String?) {
        self.link = link
        microphone.recording = recording.map(URL.init(fileURLWithPath:))
    }

    func start() {
        microphone.onText = { [link] text, final in link.send(["heard": text, "final": final]) }
        microphone.onEarly = { [link] text, final in link.send(["early": text, "final": final]) }
        microphone.onLevel = { [model] level in
            DispatchQueue.main.async { model.level += (level - model.level) * (level > model.level ? 0.6 : 0.2) }
        }
        link.read({ [weak self] in self?.receive($0) }, closed: { [ducker] in ducker.stopNow(); NSApp.terminate(nil) })
        link.send(["hello": "screen"])
        model.press = { [link] key in link.send(["key": key]) }
        keys.set(.listen, on: true)
        menuBar.isPaused = false
        Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkMouse() }
        }
        Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkOtherApps() }
        }
        Task { [microphone, link] in
            do { try await microphone.start() } catch {
                let reason = (error as? Microphone.Problem)?.rawValue ?? error.localizedDescription
                link.send(["problem": reason])
            }
        }
    }

    /// Grow while the mouse is on the pill. Clicks go through to what is behind it, unless it is grown.
    private func checkMouse() {
        let hovered = model.state != "idle" && panel.isHovered(model.pillFrame)
        guard hovered != model.expanded else { return }
        model.expanded = hovered
        panel.ignoresMouseEvents = !hovered
        if !hovered, latest.0 == "idle" { hide(after: 0.6) }
    }

    /// Step aside as soon as a call, a voice message or a recording starts in another app.
    private func checkOtherApps() {
        let recording = OtherApps.recording()
        if !recording.isEmpty { lastRecording = .now }
        let busy = -lastRecording.timeIntervalSinceNow < 1.5  // apps often stop and start again
        guard busy != microphone.isPaused else { return }
        microphone.isPaused = busy
        menuBar.isPaused = busy
        link.send(["busy": recording])
    }

    private func receive(_ message: [String: Any]) {
        if let names = message["names"] as? [String] { Task { [microphone] in await microphone.expect(names) } }
        if let duck = message["duck"] as? Bool { ducker.setQuiet(duck) }
        if message["flash"] != nil { flash("cancelled") }
        if let state = message["state"] as? String {
            latest = (state, message["text"] as? String ?? "")
            if state != "idle" {
                show(state, latest.1)
            } else if flashing == nil {
                hide(after: ["speaking", "note"].contains(model.state) ? 2 : 0)  // time to finish reading
            }
        }
    }

    private func flash(_ state: String) {
        flashing?.cancel()
        show(state, "")
        flashing = Task {
            try? await Task.sleep(for: .seconds(0.9))
            guard !Task.isCancelled else { return }
            flashing = nil
            if latest.0 == "idle" { hide(after: 0) } else { show(latest.0, latest.1) }
        }
    }

    private func show(_ state: String, _ text: String) {
        hiding?.cancel()
        if model.state == "idle" { panel.present() }
        model.text = text
        model.state = state
        keys.set(.escape, on: state != "cancelled")
        keys.set(.send, on: state == "listening" && !text.isEmpty)
    }

    /// Close the pop-up, but not while the mouse is on it.
    private func hide(after delay: Double) {
        hiding?.cancel()
        keys.set(.escape, on: false)
        keys.set(.send, on: false)
        hiding = Task {
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled, !model.expanded else { return }
            model.state = "idle"
            try? await Task.sleep(for: .seconds(0.5))  // let it fade out first
            if !Task.isCancelled { panel.orderOut(nil) }
        }
    }
}
