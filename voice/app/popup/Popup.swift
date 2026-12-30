import AppKit
import SwiftUI

/// The small pill at the bottom of the screen: what is going on, and a button for everything you can say.
@MainActor
final class Popup: ObservableObject {
    enum State { case hidden, connecting, listening, following, thinking, speaking, working, stopping, stopped, asking, note }
    enum Button: String { case dismiss = "Dismiss", stop = "Stop", yes = "Yes", no = "No", show = "Show", signIn = "Sign in", open = "Open", update = "Update", later = "Remind me later", skip = "Skip this version"; var words: Phrase { Phrase(key: rawValue) } }

    @Published fileprivate(set) var state = State.hidden
    @Published fileprivate(set) var text = ""
    @Published fileprivate(set) var isExpanded = false
    @Published var isVoice = false  // you are talking
    @Published var timeLeft = 1.0  // of the seconds you have to start talking
    @Published var yours = ""  // your last words, as it understood them
    @Published var hasSpoken = false  // you, since it began to listen
    @Published var isTaken = false  // you have finished, and it is not clear yet what comes of it
    @Published var isFollowing = false  // it listens because it just talked, so there was no sound
    var trail = Trail()
    var keys: [Button: String] = [:]  // the shortcuts, to show while the mouse is here
    private(set) var touchedAt = 0.0
    private(set) var touchedPoint = CGPoint.zero
    var talk: () -> Void = {}  // a click on the pill itself: the same as its name
    @Published var hears = false  // you, right now
    @Published var hint = shown("Say \u{201C}Claude\u{201D} to interrupt")  // how to interrupt it
    @Published var isHeld = false  // you hold the key, so it listens until you let go
    @Published var hasWork = false  // so there is something to stop
    @Published var doing = ""  // what it is busy with, while it works
    @Published var more: Button?  // what helps with this note
    private(set) var changedAt = Date.now.timeIntervalSinceReferenceDate  // to the state it is in
    fileprivate var frame = CGRect.zero
    /// Where it is on the screen, for the small sign that steps aside. Nothing while it is hidden.
    var place: CGRect? { state == .hidden ? nil : panel.place(of: frame) }
    private var hiding: Task<Void, Never>?
    @Published var isAtTop = false { didSet { if isAtTop != oldValue { move() } } }
    var screen: String? { didSet { if screen != oldValue { move() } } }  // its name, or the one with the mouse
    private func move() { if state != .hidden { panel.present(atTop: isAtTop, on: screen) } }
    private lazy var panel = Panel(popup: self)
    /// A new window each time: one that lives for hours can get stuck on a single desktop, and is missing on all others.
    private func appear() {
        panel.close()
        panel = Panel(popup: self)
        panel.present(atTop: isAtTop, on: screen)
    }
    var press: (Button) -> Void = { _ in }

    init() {
        Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.checkMouse() } }
    }

    func touch(at point: CGPoint) {
        (touchedAt, touchedPoint) = (Date.now.timeIntervalSinceReferenceDate, point)
        talk()
    }

    func show(_ new: State, _ text: String = "") {
        guard new != state || text != self.text else { return }
        if new == .hidden { return hide() }
        hiding?.cancel()
        hiding = nil
        if state == .hidden { appear() }
        if new != state { changedAt = Date.now.timeIntervalSinceReferenceDate }
        (state, self.text) = (new, text)
    }

    fileprivate func moved(to date: Date) -> Double {
        trail.move(to: date.timeIntervalSinceReferenceDate)
        return date.timeIntervalSinceReferenceDate
    }

    /// Right now, also under the mouse: you asked for it.
    func dismiss() {
        hiding?.cancel()
        hiding = nil
        hover.leave()
        isExpanded = false
        (state, text) = (.hidden, "")
        panel.ignoresMouseEvents = true
        hiding = Task {
            try? await Task.sleep(for: .seconds(0.4))
            if !Task.isCancelled { panel.orderOut(nil); hiding = nil }
        }
    }

    /// Without a sound or a trace: a flight goes on from here, and the next one opens anew.
    func vanish() {
        hiding?.cancel()
        hiding = nil
        hover.leave()
        isExpanded = false
        panel.orderOut(nil)
        (state, text) = (.hidden, "")
    }

    /// What it says, for the flight.
    var line: String { state == .working ? doing.isEmpty ? shown("Working") : doing : text }
    /// Where a bubble opens, as a closed one.
    var spot: CGRect? {
        guard let area = Panel.screen(screen)?.visibleFrame else { return nil }
        return CGRect(x: area.midX - 28, y: isAtTop ? area.maxY - 80 : area.minY + 24, width: 56, height: 56)
    }

    /// Not at once, so that you can finish reading, and never while the mouse is on it.
    private func hide() {
        guard hiding == nil, state != .hidden else { return }
        hiding = Task {
            try? await Task.sleep(for: .seconds(state == .speaking || state == .note ? 2.5 : state == .stopped ? 1.2 : 0.2))
            while isExpanded, !Task.isCancelled { try? await Task.sleep(for: .seconds(0.5)) }
            guard !Task.isCancelled else { return }
            (state, text) = (.hidden, "")
            try? await Task.sleep(for: .seconds(0.4))
            if !Task.isCancelled { panel.orderOut(nil) }
            hiding = nil
        }
    }

    /// Clicks go through to what is behind it, unless the mouse is on the pill.
    private func checkMouse() {
        if state != .hidden, let pill = panel.place(of: frame) { hover.update(NSEvent.mouseLocation, on: pill) } else { hover.leave() }
        guard hover.isOn != isExpanded else { return }
        isExpanded = hover.isOn
        panel.ignoresMouseEvents = !hover.isOn
    }
    private var hover = Hover()
}

/// A see-through window above everything. It never takes the focus.
private final class Panel: NSPanel {
    init(popup: Popup) {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 780, height: 560), styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        level = .statusBar
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        let view = ClickableView(rootView: PopupView(popup: popup))
        view.sizingOptions = []  // else long text stretches the window
        contentView = view
        view.layoutSubtreeIfNeeded()  // empty at first, so that the pill can grow in
    }

    /// SwiftUI measures from the top, the screen from the bottom.
    func place(of pill: CGRect) -> CGRect? {
        isVisible ? CGRect(x: frame.minX + pill.minX, y: frame.maxY - pill.maxY, width: pill.width, height: pill.height) : nil
    }

    /// macOS calls the one of the Mac in another way since the app has French texts. The settings can still have the name from before.
    private static func builtIn(_ name: String?) -> NSScreen? {
        guard name?.hasPrefix("Built-in") == true else { return nil }
        return NSScreen.screens.first { ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID).map { CGDisplayIsBuiltin($0) != 0 } == true }
    }
    static func screen(_ name: String?) -> NSScreen? { NSScreen.screens.first { $0.localizedName == name } ?? builtIn(name) ?? NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main }

    /// Just above the Dock, or just below the menu bar.
    func present(atTop: Bool, on name: String?) {
        guard let area = Self.screen(name)?.visibleFrame else { return }
        setFrameOrigin(NSPoint(x: area.midX - frame.width / 2, y: atTop ? area.maxY - frame.height : area.minY))
        orderFrontRegardless()
    }
}

/// Lets a button work on the first click, even though another app is in front.
private final class ClickableView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private struct PopupView: View {
    @ObservedObject var popup: Popup

    var body: some View {
        VStack {
            if !popup.isAtTop { Spacer() }
            if popup.state != .hidden {
                TimelineView(.animation(minimumInterval: 1 / 60)) { Pill(popup: popup, time: popup.moved(to: $0.date)).id(Phrase.language) }
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { popup.frame = $0 }
                    .transition(.scale(scale: 0.4, anchor: popup.isAtTop ? .top : .bottom).combined(with: .opacity).combined(with: .offset(y: popup.isAtTop ? -30 : 30)))
            }
            if popup.isAtTop { Spacer() }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.spring(duration: 0.4, bounce: 0.35), value: popup.state)
        .animation(.spring(duration: 0.3, bounce: popup.state == .speaking ? 0 : 0.2), value: popup.text)
        .animation(.spring(duration: 0.3, bounce: 0.1), value: popup.isExpanded)
        .animation(.easeOut(duration: 0.2), value: popup.hears)
    }
}
