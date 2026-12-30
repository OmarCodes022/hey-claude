import AppKit
import SwiftUI

/// Shows the hidden terminal, for the few questions that Claude wants answered on its own screen. The keys you press go to it.
@MainActor
final class ClaudeWindow: NSObject, NSWindowDelegate {
    private let session: Session
    private let view = KeyView()
    private var window: NSWindow?
    private var timer: Timer?

    init(session: Session) {
        self.session = session
        super.init()
        view.onKeys = { session.press($0) }
    }

    /// It came up by itself for a question, and goes away by itself once nothing is left to answer.
    private(set) var isForQuestion = false
    private var before: NSRunningApplication?  // what you were working in
    static let size = NSSize(width: 1_110, height: 730), head = 70.0

    func show() {
        isForQuestion = false
        open()
    }

    /// Only the switch for a locked Mac. onSwitch: what it says, each time that changes.
    func showLockedSwitch(_ onSwitch: @escaping (Bool) -> Void) {
        (isForQuestion, self.onSwitch, wasOff, isDone) = (false, onSwitch, false, false)
        session.openLockedSwitch()
        open()
    }
    private var onSwitch: ((Bool) -> Void)?
    private var wasOff = false, isDone = false  // it was turned on in this window, so there is nothing left to do in it

    func showQuestion() {
        guard window?.isVisible != true else { return open() }  // you opened it, so you close it
        (isForQuestion, before) = (true, NSWorkspace.shared.frontmostApplication)
        open()
    }

    func closeQuestion() {
        guard isForQuestion else { return }
        let before = before
        window?.close()
        before?.activate()
    }

    /// Also when you close it yourself. Then nothing comes to the front later, and nothing is drawn that nobody sees.
    func windowWillClose(_: Notification) {
        (isForQuestion, before) = (false, nil)
        head?.removeFromSuperview()
        if onSwitch != nil { session.closeLockedSwitch() }
        onSwitch = nil
    }

    private func open() {
        if window == nil {
            let new = NSWindow(contentRect: NSRect(origin: .zero, size: Self.size), styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                               backing: .buffered, defer: false)
            new.title = "Claude"
            (new.titleVisibility, new.titlebarAppearsTransparent) = (.hidden, true)
            (new.appearance, new.backgroundColor) = (NSAppearance(named: .darkAqua), NSColor(Look.back))
            new.isReleasedWhenClosed = false
            new.delegate = self
            new.contentView = view
            new.center()
            window = new
        }
        showHead()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        window?.makeFirstResponder(view)
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.draw() } }
    }
    private var head: NSView?
    /// In another language.
    func retitle() { if head?.superview != nil { showHead() } }
    private func showHead() {
        head?.removeFromSuperview()
        let new = NSHostingView(rootView: Head(isQuestion: isForQuestion, isSwitch: onSwitch != nil, isDone: isDone))
        new.frame = NSRect(x: 0, y: 0, width: Self.size.width, height: Self.head)
        view.addSubview(new)
        head = new
    }

    private func draw() {
        guard window?.isVisible == true else { timer?.invalidate(); return }
        view.lines = session.lines
        guard let onSwitch, let isOn = LockedSwitch.read(session.lines) else { return }
        onSwitch(isOn)
        if !isOn { wasOff = true }
        guard isOn, wasOff, !isDone else { return }
        isDone = true
        showHead()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { [weak self] in if let self, isDone, self.onSwitch != nil { window?.close() } }
    }

    /// For pictures of it, also while the Mac is locked.
    func picture() -> Data? {
        guard let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: image)
        return image.representation(using: .png, properties: [:])
    }
}

/// Above the terminal: what this is, and what to do.
private struct Head: View {
    let isQuestion: Bool, isSwitch: Bool, isDone: Bool
    @Environment(\.accessibilityReduceMotion) private var isCalm

    var body: some View {
        HStack(spacing: 13) {
            TimelineView(.animation(minimumInterval: 1 / 30, paused: isCalm)) { Logo(time: isCalm ? 0 : $0.date.timeIntervalSinceReferenceDate, size: 34) }
            VStack(alignment: .leading, spacing: 2) {
                Text(shown(isQuestion ? "Claude needs your answer" : isDone ? "It is on" : isSwitch ? "Turn on \u{201C}\(LockedSwitch.name)\u{201D}" : "Claude\u{2019}s own screen")).font(.system(size: 15, weight: .bold)).foregroundStyle(.white.opacity(0.95))
                Text(shown(isQuestion ? "Choose with the arrow keys, then press Return. This closes by itself." : isDone ? "Claude also works while your Mac is locked. This closes by itself." : isSwitch ? "Press the arrow down, then the space bar. Then this closes by itself. Anyone near your locked Mac can give Claude work with it." : "The hidden window it works in. The keys you press go to it."))
                    .font(.system(size: 12)).foregroundStyle(.white.opacity(0.58))
            }
            Spacer()
        }
        .padding(.leading, 84).padding(.trailing, 20).frame(maxHeight: .infinity)
        .background(orange.opacity(isQuestion ? 0.13 : 0.05))
        .overlay(alignment: .bottom) { Rectangle().fill(orange.opacity(isQuestion ? 0.75 : 0.25)).frame(height: 1.5) }
        .ignoresSafeArea()
    }
}

private final class KeyView: NSView {
    // For VoiceOver, or nobody who cannot see it could answer a question here.
    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .textArea }
    override func accessibilityLabel() -> String? { shown("Claude\u{2019}s screen") }
    override func accessibilityValue() -> Any? { lines.map { $0.trimmingCharacters(in: .whitespaces) }.filter { $0.contains { $0.isLetter } }.joined(separator: "\n") }

    private static let font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular), bold = NSFont.monospacedSystemFont(ofSize: 12, weight: .bold)
    private static let special: [UInt16: String] = [126: "\u{1B}[A", 125: "\u{1B}[B", 124: "\u{1B}[C", 123: "\u{1B}[D"]
    var onKeys: (String) -> Void = { _ in }
    var lines: [String] = [] { didSet { if lines != oldValue { needsDisplay = true } } }

    override var acceptsFirstResponder: Bool { true }
    override var isFlipped: Bool { true }

    override func keyDown(with event: NSEvent) {
        if let keys = Self.special[event.keyCode] ?? event.characters { onKeys(keys) }
    }

    @objc func paste(_: Any?) { if let text = NSPasteboard.general.string(forType: .string) { onKeys("\u{1B}[200~\(text)\u{1B}[201~") } }

    /// The line one stands on is orange, as everything here that waits for you.
    override func draw(_ dirty: NSRect) {
        NSColor(Look.back).setFill()
        bounds.fill()
        for (index, line) in lines.enumerated() where line.contains(where: { $0 != " " }) {
            let isChosen = line.drop { $0 == " " || $0 == "\u{2502}" }.hasPrefix("\u{276F}"), isRule = line.allSatisfy { " \u{2500}\u{2501}\u{2550}\u{254C}".contains($0) }
            let color = isChosen ? NSColor(orange) : NSColor(white: isRule ? 0.32 : 0.88, alpha: 1)
            (line as NSString).draw(at: NSPoint(x: 18, y: ClaudeWindow.head + 10 + CGFloat(index) * 16), withAttributes: [.font: isChosen ? Self.bold : Self.font, .foregroundColor: color])
        }
    }
}
