import AppKit

/// Shows the hidden terminal, for the few questions that Claude wants answered on its own screen. The keys you press go to it.
@MainActor
final class ClaudeWindow: NSObject {
    private let session: Session
    private let view = KeyView()
    private var window: NSWindow?
    private var timer: Timer?

    init(session: Session) {
        self.session = session
        super.init()
        view.onKeys = { session.press($0) }
    }

    func show() {
        if window == nil {
            let new = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1_110, height: 660), styleMask: [.titled, .closable, .miniaturizable],
                               backing: .buffered, defer: false)
            new.title = "Claude"
            new.isReleasedWhenClosed = false
            new.contentView = view
            new.center()
            window = new
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        window?.makeFirstResponder(view)
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.draw() } }
    }

    private func draw() {
        guard window?.isVisible == true else { timer?.invalidate(); return }
        view.lines = session.lines
    }
}

private final class KeyView: NSView {
    private static let font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
    private static let special: [UInt16: String] = [126: "\u{1B}[A", 125: "\u{1B}[B", 124: "\u{1B}[C", 123: "\u{1B}[D"]
    var onKeys: (String) -> Void = { _ in }
    var lines: [String] = [] { didSet { if lines != oldValue { needsDisplay = true } } }

    override var acceptsFirstResponder: Bool { true }
    override var isFlipped: Bool { true }

    override func keyDown(with event: NSEvent) {
        if let keys = Self.special[event.keyCode] ?? event.characters { onKeys(keys) }
    }

    @objc func paste(_: Any?) { if let text = NSPasteboard.general.string(forType: .string) { onKeys("\u{1B}[200~\(text)\u{1B}[201~") } }

    override func draw(_ dirty: NSRect) {
        NSColor(white: 0.09, alpha: 1).setFill()
        bounds.fill()
        let look: [NSAttributedString.Key: Any] = [.font: Self.font, .foregroundColor: NSColor(white: 0.9, alpha: 1)]
        for (index, line) in lines.enumerated() where line.contains(where: { $0 != " " }) {
            (line as NSString).draw(at: NSPoint(x: 12, y: 10 + CGFloat(index) * 16), withAttributes: look)
        }
    }
}
