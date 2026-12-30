import AppKit
import SwiftUI

/// The small sign for jobs that go on behind: a burst at the edge of the screen that turns slowly. With the mouse on it, it
/// becomes a list. You can drag it, and it glides to the nearest place on the edge.
@MainActor
final class Sign: ObservableObject {
    struct Job: Equatable { let id: String; var title: String, since: Date, detail = "" }
    struct Row: Equatable { enum State { case runs, stopping, stopped, ended }; var job: Job, state = State.runs }
    struct Screen { let id: String, frame: CGRect, area: CGRect }

    var jobs: [Job] = [] { didSet { if jobs != oldValue { update() } } }
    var stop: (String) -> Void = { _ in }  // the id of the job
    var place: String {
        get { edge.text }
        set { if let new = Edge(newValue), new != edge { edge = new; settle() } }
    }
    var placed: (String) -> Void = { _ in }  // you have dragged it, so this is to be saved
    var avoid: CGRect? { didSet { if avoid != oldValue { settle() } } }  // the big bubble, on the screen

    var index = 0 { didSet { if index != oldValue { settle() } } }  // its place among the others
    var home: String? { didSet { if home != oldValue { settle() } } }  // the screen it is on: where you talked last, or where you dragged it
    var fades = true  // when it comes. Not after a flight
    @Published var isReady = false  // done, and not told yet
    static var isCalm: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    @Published private(set) var rows: [Row] = []
    @Published private(set) var isOpen = false
    @Published private(set) var layout = SignLayout(frame: .zero, isLeft: true, isUp: true)
    @Published private(set) var hovered: Int?  // the button under the mouse
    @Published private(set) var time = Date.now

    // For tests, which have no screen and no mouse
    var screens: () -> [Screen] = { NSScreen.screens.map(Screen.init) }
    var mouse: () -> CGPoint = { NSEvent.mouseLocation }
    var isPressed: () -> Bool = { NSEvent.pressedMouseButtons != 0 }
    var isCalm: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    private(set) var panel: SignPanel?
    private var edge = Edge(), hover = Hover(), isPinned = false
    private var press: (start: CGPoint, grip: CGVector, button: Int?)?, isDragged = false, hasDropped = false
    private var glide: Glide?, gliding: Timer?, watching: Timer?, dwelling: Task<Void, Never>?, renewing: Task<Void, Never>?

    init() {
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.screensDidWakeNotification, NSWorkspace.accessibilityDisplayOptionsDidChangeNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.renew() } }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.renew() } }
    }

    // Jobs

    private func update() {
        rows = Self.rows(rows, jobs, isOpen: isOpen)
        if jobs.isEmpty, !isOpen, press == nil { return hide() }
        if panel == nil, !jobs.isEmpty { appear() } else { settle(isOpen) }
    }

    /// While the list is open nothing moves under the mouse: what has ended keeps its place, and what is new comes last.
    static func rows(_ old: [Row], _ jobs: [Job], isOpen: Bool) -> [Row] {
        func row(_ job: Job) -> Row { Row(job: job, state: old.contains { $0.job.id == job.id && $0.state == .stopping } ? .stopping : .runs) }
        guard isOpen else { return jobs.map(row) }
        return old.map { gone in
            if let job = jobs.first(where: { $0.id == gone.job.id }) { return row(job) }
            return Row(job: gone.job, state: gone.state == .stopping || gone.state == .stopped ? .stopped : .ended)
        } + jobs.filter { job in !old.contains { $0.job.id == job.id } }.map(row)
    }

    /// Also for VoiceOver. When the job is still there after ten seconds, you can try again.
    func end(_ id: String) {
        guard let index = rows.firstIndex(where: { $0.job.id == id && $0.state == .runs }) else { return }
        rows[index].state = .stopping
        stop(id)
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(10))
            if let self, let index = self.rows.firstIndex(where: { $0.job.id == id && $0.state == .stopping }) { self.rows[index].state = .runs }
        }
    }

    static func age(_ since: Date, at now: Date) -> String {
        let minutes = max(0, Int(now.timeIntervalSince(since) / 60))
        return minutes == 0 ? shown("Just started") : minutes < 60 ? "\(minutes) min" : minutes % 60 == 0 ? "\(minutes / 60) h" : "\(minutes / 60) h \(minutes % 60) min"
    }

    // The list

    func open() {
        guard !isOpen, !jobs.isEmpty else { return }
        dwelling?.cancel(); dwelling = nil
        (isOpen, time, hover) = (true, .now, Hover())
        hover.update(mouse(), on: layout.frame)
        isPinned = !hover.isOn  // opened without the mouse, so it does not close because the mouse is elsewhere
        panel?.orderFrontRegardless()  // over the ones beside it
        settle(true)
        watching = every(0.1) { $0.watch() }
    }

    func close() {
        guard isOpen else { return }
        watching?.invalidate(); watching = nil
        (isOpen, isPinned, hovered) = (false, false, nil)
        update()
    }

    func toggle() { isOpen ? close() : open() }

    /// Ten times a second, but only while the list is open.
    func watch() {
        guard press == nil else { return }
        hover.update(mouse(), on: layout.frame)
        if hover.isOn { isPinned = false }
        if Date.now.timeIntervalSince(time) > 15 { time = .now }
        if !hover.isOn, !isPinned || jobs.isEmpty { close() }
    }

    // The mouse, in places on the screen

    func over(_ point: CGPoint) {
        if press != nil { return isPressed() ? () : up(at: point) }  // also called while it moves with the mouse. Else it was let go, and nobody said so
        if isOpen { return hovered = button(at: point) }
        guard !hasDropped, glide == nil, dwelling == nil else { return }
        dwelling = Task { [weak self] in  // the mouse may only pass by
            try? await Task.sleep(for: .seconds(0.15))
            guard let self, !Task.isCancelled else { return }
            self.dwelling = nil
            if self.layout.frame.contains(self.mouse()), !self.isPressed(), self.press == nil { self.open() }
        }
    }

    func left() {
        dwelling?.cancel()
        (dwelling, hovered, hasDropped) = (nil, nil, false)
    }

    func down(at point: CGPoint) {
        dwelling?.cancel(); dwelling = nil
        endGlide()
        let frame = panel?.frame ?? layout.frame, half = Edge.size / 2
        let middle = CGPoint(x: layout.isLeft ? frame.maxX - half : frame.minX + half, y: frame.midY)
        press = (point, isOpen ? .zero : CGVector(dx: middle.x - point.x, dy: middle.y - point.y), isOpen ? button(at: point) : nil)
    }

    func drag(to point: CGPoint) {
        guard let press, isDragged || hypot(point.x - press.start.x, point.y - press.start.y) > 4 else { return }
        if !isDragged { isDragged = true; close() }  // the list folds up, and you hold the sign
        guard let screen = screen(at: point) else { return }
        layout = .small(at: CGPoint(x: point.x + press.grip.dx, y: point.y + press.grip.dy), in: screen.area)
        panel?.place(layout.frame)
    }

    func up(at point: CGPoint) {
        guard let press else { return }
        let wasDragged = isDragged
        (self.press, isDragged) = (nil, false)
        if wasDragged {
            if let screen = screen(at: point) { (edge, home) = (Edge(nearest: CGPoint(x: point.x + press.grip.dx, y: point.y + press.grip.dy), in: screen.area, on: screen.id), screen.id) }
            hasDropped = true  // else the list opens where you let go
            placed(place)
            update()
        } else if let index = press.button {
            if button(at: point) == index { end(rows[index].job.id) }
        } else if !isOpen {
            update()  // it goes when the last job has ended meanwhile
            if layout.frame.contains(point) { open() }  // else it was caught on its way, and goes on
        }
    }

    private func button(at point: CGPoint) -> Int? { rows.indices.first { rows[$0].state == .runs && layout.button($0).insetBy(dx: -4, dy: -4).contains(point) } }

    // The window

    private func screen(at point: CGPoint) -> Screen? { let all = screens(); return Edge.screen(at: point, among: all.map(\.frame)).map { all[$0] } }

    func screenID(at point: CGPoint) -> String? { screen(at: point)?.id }
    /// Where it will be, also before it is there.
    var spot: CGRect? { target()?.frame }

    private func target() -> SignLayout? {
        let all = screens()
        guard let area = (all.first { $0.id == home ?? edge.screen } ?? all.first)?.area else { return nil }  // the first has the menu bar
        let middle = edge.middle(in: area, beside: avoid, index: index)
        return isOpen ? .list(at: middle, count: rows.count, in: area, beside: avoid) : .small(at: middle, in: area)
    }

    /// Goes to where it belongs. What you hold or look at stays, unless the list itself has changed.
    private func settle(_ isList: Bool = false) {
        guard let panel, press == nil, !isOpen || isList, let new = target() else { return }
        guard new != layout || panel.frame != new.frame else { return }
        layout = new
        if isCalm() { panel.place(new.frame); return arrive() }
        guard glide?.to != new.frame else { return }
        gliding?.invalidate()
        glide = Glide(from: panel.frame, to: new.frame, start: ProcessInfo.processInfo.systemUptime, seconds: isOpen ? 0.22 : 0.35)
        gliding = every(1 / 120) { $0.step() }
    }

    private func step() {
        guard let glide else { return }
        let now = ProcessInfo.processInfo.systemUptime
        panel?.place(glide.isOver(at: now) ? glide.to : glide.frame(at: now))
        if glide.isOver(at: now) { arrive() }
    }

    private func arrive() {
        endGlide()
        if !layout.frame.contains(mouse()) { hasDropped = false }
    }

    private func endGlide() { gliding?.invalidate(); (gliding, glide) = (nil, nil) }

    /// The clock runs also while a menu is open or something is dragged.
    private func every(_ seconds: Double, _ act: @escaping @MainActor (Sign) -> Void) -> Timer {
        let timer = Timer(timeInterval: seconds, repeats: true) { [weak self] _ in MainActor.assumeIsolated { if let self { act(self) } } }
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }

    /// A new window, for the reason that `Popup.appear` has. This one stays for hours, so it is also renewed while it is there.
    private func appear() {
        guard let new = target() else { return }
        endGlide()
        layout = new
        let old = panel
        panel = SignPanel(sign: self)
        panel?.appear(at: new.frame, fades: old == nil && fades && !isCalm())
        old?.close()
    }

    /// After a change of desktop, of the screens or the Dock, and when the screen wakes up. These come in groups.
    func renew() {
        renewing?.cancel()
        renewing = Task { [weak self] in
            try? await Task.sleep(for: .seconds(0.3))
            guard let self, !Task.isCancelled, self.panel != nil else { return }
            if self.press != nil, !self.isPressed() { self.up(at: self.mouse()) }
            if self.press == nil, !self.isOpen { self.appear() }
        }
    }

    /// At once: a flight goes on from here.
    func vanish() {
        endGlide()
        watching?.invalidate(); watching = nil
        dwelling?.cancel(); dwelling = nil
        panel?.close()
        (panel, isOpen, isPinned, press, fades) = (nil, false, false, nil, true)
        jobs = []
    }

    private func hide() {
        endGlide()
        panel?.fade()
        (panel, hasDropped) = (nil, false)
    }
}

extension Sign.Screen {
    /// Without the Dock, the menu bar, and the part beside the camera.
    @MainActor init(_ screen: NSScreen) {
        let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID ?? 0
        id = CGDisplayCreateUUIDFromDisplayID(number).flatMap { CFUUIDCreateString(nil, $0.takeRetainedValue()) as String? } ?? screen.localizedName
        frame = screen.frame
        var area = screen.visibleFrame
        area.size.height = min(area.maxY, screen.frame.maxY - screen.safeAreaInsets.top) - area.minY
        self.area = area
    }
}
