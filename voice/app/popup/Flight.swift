import AppKit

/// How a bubble travels between the middle and the edge: it closes around its burst, flies in a low arc, and lands with a small bounce. The burst
/// turns all the way, so that you see it is the same job.
struct Route: Equatable {
    static let travel = 0.6, close = 0.42, bounce = 0.22
    let from: CGRect, to: CGRect
    var isLanding = true  // at the edge. In the middle it opens instead

    static func seconds(isLanding: Bool) -> Double { isLanding ? travel + bounce : travel }
    var seconds: Double { Self.seconds(isLanding: isLanding) }

    /// Slow, fast, slow: the curve of the design, (0.5, 0) to (0.15, 1).
    static func ease(_ part: Double) -> Double {
        guard part > 0, part < 1 else { return min(1, max(0, part)) }
        func at(_ t: Double, _ a: Double, _ b: Double) -> Double { 3 * a * t * (1 - t) * (1 - t) + 3 * b * t * t * (1 - t) + t * t * t }
        var low = 0.0, high = 1.0
        for _ in 0..<24 { let middle = (low + high) / 2; if at(middle, 0.5, 0.15) < part { low = middle } else { high = middle } }
        return at((low + high) / 2, 0, 1)
    }

    /// As everywhere on the Mac, y grows to the top.
    func frame(at time: Double) -> CGRect {
        let way = Self.ease(time / Self.travel), size = Self.ease(time / Self.close)
        func between(_ a: Double, _ b: Double, _ part: Double) -> Double { a + (b - a) * part }
        let far = hypot(to.midX - from.midX, to.midY - from.midY), lift = min(70, far * 0.12) * sin(.pi * way), grown = bounce(at: time)
        let width = between(from.width, to.width, size) * grown, height = between(from.height, to.height, size) * grown
        return CGRect(x: between(from.midX, to.midX, way) - width / 2, y: between(from.midY, to.midY, way) + lift - height / 2, width: width, height: height)
    }

    private func bounce(at time: Double) -> Double {
        guard isLanding, time > Self.travel else { return 1 }
        let part = min(1, (time - Self.travel) / Self.bounce)
        return 1 + 0.2 * sin(part * 2 * .pi) * (1 - part)
    }

    /// The burst is left in an open bubble, and in the middle of a closed one.
    func burst(at time: Double) -> (x: Double, scale: Double) {
        let frame = frame(at: time), height = min(frame.height, 60)
        return (min(frame.width / 2, height / 2 + 2), height / Edge.size * (height > 40 ? 0.8 : 1))
    }

    /// The words are gone before it has closed.
    func words(at time: Double) -> Double { max(0, 1 - time / 0.12) }
    /// In the middle the real bubble opens over it.
    func opacity(at time: Double) -> Double { isLanding ? 1 : 1 - max(0, min(1, (time - 0.48) / 0.12)) }
}

/// One flight, in a window of its own over the whole screen. No click ever lands on it.
@MainActor
final class Flight {
    private let route: Route, panel: NSPanel, view: Bubble, ended: () -> Void
    private let start = ProcessInfo.processInfo.systemUptime
    private var clock: Timer?

    /// words: what the bubble said when it left.
    init(_ route: Route, words: String = "", ended: @escaping () -> Void) {
        (self.route, self.ended) = (route, ended)
        let room = route.from.union(route.to).insetBy(dx: -40, dy: -110)
        panel = NSPanel(contentRect: room.integral, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        view = Bubble(words)
        (panel.level, panel.isOpaque, panel.backgroundColor, panel.hasShadow, panel.ignoresMouseEvents, panel.hidesOnDeactivate, panel.isReleasedWhenClosed) = (.statusBar, false, .clear, false, true, false, false)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = view
        draw(0)
        panel.orderFrontRegardless()
        let clock = Timer(timeInterval: 1 / 120, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.step() } }
        RunLoop.main.add(clock, forMode: .common)
        self.clock = clock
    }

    private func step() {
        let time = ProcessInfo.processInfo.systemUptime - start
        guard time >= route.seconds else { return draw(time) }
        draw(route.seconds)
        end()
    }

    /// Also when it is needed no more: whoever waits for it is told.
    func end() {
        guard clock != nil else { return }
        clock?.invalidate()
        clock = nil
        ended()
        panel.close()
    }

    private func draw(_ time: Double) {
        let burst = route.burst(at: time)
        view.draw(route.frame(at: time).offsetBy(dx: -panel.frame.minX, dy: -panel.frame.minY), burst: burst.x, scale: burst.scale, words: route.words(at: time), opacity: route.opacity(at: time))
    }

    final class Bubble: NSView {
        private let shape = CALayer(), rays = Turning.Rays(), words = CATextLayer()

        init(_ text: String) {
            super.init(frame: .zero)
            wantsLayer = true
            layer?.addSublayer(shape)
            (shape.backgroundColor, shape.borderColor, shape.borderWidth) = (NSColor(white: 0.07, alpha: 0.95).cgColor, NSColor(white: 1, alpha: 0.18).cgColor, 1)
            (shape.shadowOpacity, shape.shadowRadius, shape.shadowOffset) = (0.4, 12, CGSize(width: 0, height: -5))
            (words.string, words.fontSize, words.font, words.foregroundColor, words.contentsScale) = (text, 15, NSFont.systemFont(ofSize: 15, weight: .medium), NSColor(white: 1, alpha: 0.9).cgColor, 2)
            layer?.addSublayer(words)
            addSubview(rays)
            rays.frame = CGRect(x: 0, y: 0, width: Edge.size, height: Edge.size)
            rays.isStill = false
            words.zPosition = 1
            rays.layer?.zPosition = 2  // AppKit puts the layer of a view below the others
            rays.layoutSubtreeIfNeeded()
        }
        required init?(coder: NSCoder) { nil }

        func draw(_ frame: CGRect, burst: Double, scale: Double, words part: Double, opacity: Double) {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            (shape.frame, shape.cornerRadius) = (frame, min(30, frame.height / 2))
            shape.shadowPath = CGPath(roundedRect: shape.bounds, cornerWidth: shape.cornerRadius, cornerHeight: shape.cornerRadius, transform: nil)
            words.frame = CGRect(x: frame.minX + 64, y: frame.midY - 10, width: max(0, frame.width - 80), height: 20)
            words.opacity = Float(part)
            rays.setFrameOrigin(CGPoint(x: frame.minX + burst - Edge.size / 2, y: frame.midY - Edge.size / 2))
            rays.scale = scale
            layer?.opacity = Float(opacity)
            CATransaction.commit()
        }
    }
}
