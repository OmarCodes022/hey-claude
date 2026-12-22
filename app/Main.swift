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
                      ("thinking", ""), ("working", "Working on it"), ("speaking", "Tests pass. One file still needs your decision."), ("more", "It will rain tomorrow in Paris."),
                      ("asking", "Iconik MCP wants to run this command: git push origin main. Allow it?"),
                      ("done", "Nothing is playing"), ("song", ""), ("volume", ""),
                      ("cancelled", "")]
        let card = Card(["title": "Snooze", "artist": "SZA", "level": 40])
        for (index, (state, text)) in states.enumerated() {
            let renderer = ImageRenderer(content: Pill(state: state == "more" ? "speaking" : state, text: text, level: 0.6, time: 1.3, card: card, more: state == "more").padding(30))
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
    private var latest = ("idle", "", Card(), false)
    private var lastRecording = Date.distantPast

    init(link: Link, recording: String?) {
        self.link = link
        microphone.recording = recording.map(URL.init(fileURLWithPath:))
    }

    func start() {
        microphone.onText = { [link, words = microphone.words] text, rest, final in
            link.send(["heard": text, "rest": rest ?? NSNull(), "final": final, "played": words.wasPlayback])
        }
        microphone.words.onCall = { [link] in link.send(["called": true]) }
        microphone.words.onSend = { [link] in link.send(["sent": true]) }
        microphone.onEarly = { [link, words = microphone.words] text, final in link.send(["early": text, "final": final, "played": words.wasPlayback]) }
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
        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [microphone] _ in microphone.words.playback.follow() }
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
        if !hovered, latest.0 == "idle" { hide(after: 1.5) }
    }

    /// Step aside as soon as a call, a voice message or a recording starts in another app.
    private func checkOtherApps() {
        let recording = OtherApps.recording()
        if !recording.isEmpty { lastRecording = .now }
        if microphone.seemsDeaf, latest.0 == "idle" {
            link.send(["problem": "Speech recognition stopped, starting again"])
            return NSApp.terminate(nil)
        }
        let busy = -lastRecording.timeIntervalSinceNow < 1.5  // apps often stop and start again
        guard busy != microphone.isPaused else { return }
        microphone.isPaused = busy
        menuBar.isPaused = busy
        link.send(["busy": recording])
    }

    private func receive(_ message: [String: Any]) {
        if let names = message["names"] as? [String] { Task { [microphone] in await microphone.expect(names) } }
        if let paths = message["sounds"] as? [String: String] { microphone.words.use(paths) }
        if let path = message["record"] as? String { microphone.tape = path.isEmpty ? nil : URL(fileURLWithPath: path) }
        if let duck = message["duck"] as? Bool { ducker.setQuiet(duck) }
        if let state = message["flash"] as? String { flash(state, message["text"] as? String ?? "", Card(message)) }
        if let state = message["state"] as? String {
            if state == "listening", latest.0 != "listening", microphone.recording == nil { Chime.play() }
            latest = (state, message["text"] as? String ?? "", Card(message), message["more"] as? Bool ?? false)
            microphone.words.isOpen = state == "listening"
            if state != "idle" {
                show(state, latest.1, latest.2)
            } else if flashing == nil {
                hide(after: ["speaking", "note", "song"].contains(model.state) ? 2 : 0)  // time to finish reading
            }
        }
    }

    /// Show something for a moment, then go back to what was there.
    private func flash(_ state: String, _ text: String, _ card: Card) {
        flashing?.cancel()
        show(state, text, card)
        keys.set(.escape, on: false)
        flashing = Task {
            try? await Task.sleep(for: .seconds(state == "cancelled" ? 0.9 : 2.4))
            guard !Task.isCancelled else { return }
            flashing = nil
            if latest.0 == "idle" { hide(after: 0) } else { show(latest.0, latest.1, latest.2) }
        }
    }

    private func show(_ state: String, _ text: String, _ card: Card) {
        hiding?.cancel()
        if model.state == "idle" { panel.present() }
        model.text = text
        model.card = card
        model.more = latest.3
        model.state = state
        keys.set(.escape, on: state != "working")  // you are using other apps meanwhile, and need the key there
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
