import AppKit
import SwiftUI

/// What you see: a burst on a dark disc, or a line for each job.
struct SignView: View {
    @ObservedObject var sign: Sign

    private var side: HorizontalAlignment { sign.layout.isLeft ? .trailing : .leading }
    private var corner: Alignment { Alignment(horizontal: side, vertical: sign.layout.isUp ? .bottom : .top) }

    var body: some View {
        GeometryReader { room in
            let shape = RoundedRectangle(cornerRadius: min(room.size.height / 2, 18), style: .circular)  // the other style draws lines beside a full circle
            let inset = min(room.size.height, SignLayout.row) / 2  // the burst stays where it is while the list grows
            Group { if sign.isOpen { list } else { small } }
                .offset(x: (sign.isOpen ? inset - SignLayout.row / 2 : inset - Edge.size / 2) * (sign.layout.isLeft ? -1 : 1),
                        y: (sign.isOpen ? inset - SignLayout.row / 2 : inset - Edge.size / 2) * (sign.layout.isUp ? -1 : 1))
                .frame(width: room.size.width, height: room.size.height, alignment: corner)
                .background(shape.fill(Color(white: 0.07).opacity(0.95)))
                .clipShape(shape)
                .overlay(shape.strokeBorder(.white.opacity(sign.isOpen ? 0.28 : 0.18), lineWidth: 1))
                .overlay { if sign.isReady { Ring(isStill: sign.isCalm()) } }
        }
        .environment(\.colorScheme, .dark)
    }

    // Small

    private var small: some View {
        Turning(isStill: sign.isReady || sign.isCalm()).frame(width: Edge.size, height: Edge.size)
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(shown("Claude is working in the background"))
        .accessibilityValue(sign.rows.map(\.job.title).joined(separator: ", "))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { sign.toggle() }
        .accessibilityActions { ForEach(sign.rows, id: \.job.id) { row in Button(shown("Stop \(row.job.title)")) { sign.end(row.job.id) } } }
    }

    // The list

    private var list: some View {
        let all = Array(sign.rows.enumerated())
        return VStack(spacing: 0) { ForEach(sign.layout.isUp ? all.reversed() : all, id: \.element.job.id) { line($0.offset, $0.element) } }
            .frame(width: SignLayout.width)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(shown("Working in the background"))
            .accessibilityAction(.escape) { sign.close() }
    }

    private func line(_ index: Int, _ row: Sign.Row) -> some View {
        let isOver = row.state == .ended || row.state == .stopped
        return HStack(spacing: 0) {
            if sign.layout.isLeft { button(index, row) }
            if !sign.layout.isLeft { burst(isOver) }
            VStack(alignment: .leading, spacing: 1) {
                Text(row.job.title).font(.system(size: 13, weight: .medium)).minimumScaleFactor(0.8).foregroundStyle(.white.opacity(isOver ? 0.55 : 0.95))
                Text(detail(row)).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6)).monospacedDigit()
            }
            .lineLimit(1).truncationMode(.tail)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            if sign.layout.isLeft { burst(isOver) }
            if !sign.layout.isLeft { button(index, row) }
        }
        .frame(height: SignLayout.row)
        .overlay(alignment: .top) { if index != (sign.layout.isUp ? sign.rows.count - 1 : 0) { Rectangle().fill(.white.opacity(0.1)).frame(height: 1).padding(.horizontal, 12) } }
    }

    private func burst(_ isOver: Bool) -> some View {
        Turning(isStill: isOver || sign.isCalm()).opacity(isOver ? 0.35 : 1).frame(width: SignLayout.row, height: SignLayout.row).accessibilityHidden(true)
    }

    private func detail(_ row: Sign.Row) -> String {
        [Sign.age(row.job.since, at: sign.time), row.job.detail].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    /// The same red as in the big bubble. The place is the one of `SignLayout.button`.
    @ViewBuilder private func button(_ index: Int, _ row: Sign.Row) -> some View {
        let size = SignLayout.button
        if row.state == .runs {
            Text(shown("Stop")).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.95)).frame(width: size.width, height: size.height)
                .background(Capsule().fill(Color(red: 0.86, green: 0.25, blue: 0.22).opacity(sign.hovered == index ? 1 : 0.55))).padding(.horizontal, 10)
                .accessibilityElement(children: .ignore).accessibilityLabel(shown("Stop \(row.job.title)")).accessibilityAddTraits(.isButton).accessibilityAction { sign.end(row.job.id) }
        } else {
            Text(shown(row.state == .stopping ? "Stopping" : row.state == .stopped ? "Stopped" : "Ended"))
                .font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.6)).frame(width: size.width, height: size.height).padding(.horizontal, 10)
        }
    }
}

/// Done, and waiting for a pause to tell you.
private struct Ring: View {
    let isStill: Bool
    @State private var isBright = false

    var body: some View {
        Circle().strokeBorder(Color(red: 1, green: 0.85, blue: 0.77), lineWidth: 2.5).opacity(isBright || isStill ? 1 : 0.4)
            .onAppear { if !isStill { withAnimation(.easeInOut(duration: 0.65).repeatForever()) { isBright = true } } }
    }
}

/// The burst, turned by the system and not by the app: it can be there for hours. The same rays and the same wave as in `Burst`.
struct Turning: NSViewRepresentable {
    let isStill: Bool

    func makeNSView(context: Context) -> Rays { Rays() }
    func updateNSView(_ view: Rays, context: Context) { view.isStill = isStill }

    final class Rays: NSView {
        private static let lengths: [CGFloat] = [1, 0.8, 0.94, 0.76, 1, 0.84, 0.9, 0.78, 0.97, 0.82, 0.92, 0.79]
        private let wheel = CALayer()
        var scale = 1.0 { didSet { if scale != oldValue { wheel.transform = CATransform3DMakeScale(scale, scale, 1) } } }
        var isStill = true { didSet { if isStill != oldValue { turn() } } }

        init() {
            super.init(frame: .zero)
            wantsLayer = true
            layer?.addSublayer(wheel)
            for (index, length) in Self.lengths.enumerated() {
                let ray = CALayer(), unit = Edge.size / 28, size = CGSize(width: 2.2 * unit, height: 7.6 * unit * length)
                ray.bounds = CGRect(origin: .zero, size: size)
                ray.cornerRadius = size.width / 2
                ray.backgroundColor = NSColor(orange).cgColor
                ray.anchorPoint = CGPoint(x: 0.5, y: -1.7 * unit / size.height)  // so that it turns around the middle
                ray.transform = CATransform3DMakeRotation(-Double(index) * .pi / 6, 0, 0, 1)
                ray.opacity = Float(Self.light(index, at: 0))
                wheel.addSublayer(ray)
            }
        }
        required init?(coder: NSCoder) { nil }

        override func layout() {
            super.layout()
            wheel.position = CGPoint(x: bounds.midX, y: bounds.midY)
        }

        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); turn() }

        /// The wave of `Burst`: 1 for the ray it is on, fading behind it.
        private static func light(_ index: Int, at part: Double) -> Double {
            let behind = (part * 12 - Double(index) + 24).truncatingRemainder(dividingBy: 12)
            return 0.45 + 0.55 * max(exp(-behind / 2.8), exp(-(12 - behind) / 0.7))
        }

        private func turn() {
            wheel.removeAllAnimations()
            wheel.sublayers?.forEach { $0.removeAllAnimations() }
            guard !isStill, window != nil else { return }
            let round = CABasicAnimation(keyPath: "transform.rotation.z")
            (round.fromValue, round.toValue) = (0, -2 * Double.pi)
            go(round, on: wheel, seconds: 40)
            for (index, ray) in (wheel.sublayers ?? []).enumerated() {
                let wave = CAKeyframeAnimation(keyPath: "opacity")
                wave.values = (0...24).map { Self.light(index, at: Double($0) / 24) }
                go(wave, on: ray, seconds: 2.6)
            }
        }

        /// Few pictures a second are enough for something this slow. It begins long ago, so that a new window goes on where the old one was.
        private func go(_ animation: CAAnimation, on layer: CALayer, seconds: Double) {
            (animation.duration, animation.repeatCount, animation.beginTime, animation.isRemovedOnCompletion) = (seconds, .infinity, 0.001, false)
            animation.preferredFrameRateRange = CAFrameRateRange(minimum: 8, maximum: 15, preferred: 12)
            layer.add(animation, forKey: "turn")
        }
    }
}
