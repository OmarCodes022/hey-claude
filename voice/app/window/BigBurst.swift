import SwiftUI

/// Claude's burst, large and alive, for the page on which one says the name ten times: twelve rays that are all a bit different, as in the
/// real mark. It breathes, opens up with your voice, and is happy about each good try. The pop-up has a small one of its own: `Burst`.
struct BigBurst: View {
    let time: Double
    var level = 0.0  // of your voice, from 0 to 1
    var cheer = Double.infinity  // seconds since the last good try
    var isWorking = false
    var size: CGFloat = 250

    /// Seconds. After that a good try is over.
    static let joy = 1.3

    /// Where a ray points, from the top, how far it goes, and how wide it is at both ends. The longest is 1.
    private struct Ray { let turn: Double, length: CGFloat, root: CGFloat, tip: CGFloat, cut: CGFloat }
    private static let rays: [Ray] = [
        .init(turn: 7, length: 0.9, root: 0.12, tip: 0.19, cut: 0.12), .init(turn: 39.2, length: 0.91, root: 0.27, tip: 0.235, cut: -0.2),
        .init(turn: 79.5, length: 0.87, root: 0.19, tip: 0.15, cut: 0.22), .init(turn: 101.5, length: 0.88, root: 0.06, tip: 0.215, cut: 0.25),
        .init(turn: 131.6, length: 0.9, root: 0.13, tip: 0.105, cut: -0.25), .init(turn: 151, length: 0.86, root: 0.22, tip: 0.17, cut: 0.2),
        .init(turn: 186.3, length: 0.9, root: 0.1, tip: 0.18, cut: -0.15), .init(turn: 215.8, length: 0.92, root: 0.14, tip: 0.14, cut: 0.25),
        .init(turn: 238, length: 0.88, root: 0.11, tip: 0.165, cut: -0.25), .init(turn: 271.5, length: 0.97, root: 0.08, tip: 0.13, cut: 0.15),
        .init(turn: 303.3, length: 0.96, root: 0.14, tip: 0.2, cut: -0.25), .init(turn: 333.3, length: 1, root: 0.17, tip: 0.235, cut: 0.12),
    ]
    private static let light = Color(hex: 0xE28763), main = Color(hex: 0xD97757), deep = Color(hex: 0xCE6A48)

    var body: some View {
        Canvas { context, area in
            let middle = CGPoint(x: area.width / 2, y: area.height / 2), radius = area.width * 0.31
            context.translateBy(x: middle.x, y: middle.y)
            glow(context, radius)
            context.rotate(by: .degrees(lean))
            var mark = Path()
            for index in Self.rays.indices { mark.addPath(ray(index, radius)) }
            if cheer < Self.joy { echo(context, mark) }
            let shade = Gradient(stops: [.init(color: Self.light, location: 0), .init(color: Self.main, location: 0.45), .init(color: Self.main, location: 0.75), .init(color: Self.deep, location: 1)])
            context.fill(mark, with: .radialGradient(shade, center: CGPoint(x: -radius * 0.12, y: -radius * 0.16), startRadius: 0, endRadius: radius * 1.3))
        }
        .frame(width: size, height: size).accessibilityHidden(true)
    }

    // How it moves

    private var breath: Double { sin(time * 1.35) }
    /// The whole mark, a little to both sides. While it works it goes around.
    private var lean: Double { (isWorking ? time * 14 : 1.6 * sin(time * 0.62)) + 24 * bounce(cheer) }
    /// Up at once, then swinging back to nothing.
    private func bounce(_ age: Double) -> Double { age < 0 || age > Self.joy ? 0 : exp(-age * 4.2) * sin(age * 10.5) }

    /// How long a ray is right now. Each one has its own pace, so that it never looks like a machine.
    private func reach(_ index: Int) -> Double {
        let own = Double(index)
        let rest = 0.9 + 0.022 * breath + 0.02 * sin(time * (0.9 + 0.13 * (own * 5).truncatingRemainder(dividingBy: 7)) + own * 2.4)
        let voice = level * (0.2 + 0.13 * sin(time * 9 + own * 2.1) * sin(time * 5.3 + own * 4.7))
        let joy = 0.34 * bounce(cheer - own * 0.012)
        return rest + voice + joy - (isWorking ? 0.2 * (1 - wave(index)) : 0)
    }

    /// 1 for the ray that has its turn while it works, and less for those it has left behind.
    private func wave(_ index: Int) -> Double {
        let behind = (time / 1.9 * 12 - Double(index)).truncatingRemainder(dividingBy: 12)
        return exp(-behind / 3.4) + exp(-(12 - behind) / 0.8)
    }

    private func ray(_ index: Int, _ radius: CGFloat) -> Path {
        let ray = Self.rays[index], end = radius * ray.length * reach(index), thick = radius * (1 + 0.12 * level)
        let root = thick * ray.root / 2, tip = thick * ray.tip / 2, corner = tip * 0.4, slant = tip * ray.cut
        var path = Path()
        path.move(to: CGPoint(x: -root, y: 0))
        // The end is cut a bit slanted, with soft corners.
        path.addArc(tangent1End: CGPoint(x: -tip, y: -end + tip * 0.62 + slant), tangent2End: CGPoint(x: -tip * 0.45, y: -end), radius: corner)
        path.addArc(tangent1End: CGPoint(x: -tip * 0.45, y: -end), tangent2End: CGPoint(x: tip * 0.45, y: -end), radius: corner)
        path.addArc(tangent1End: CGPoint(x: tip * 0.45, y: -end), tangent2End: CGPoint(x: tip, y: -end + tip * 0.62 - slant), radius: corner)
        path.addArc(tangent1End: CGPoint(x: tip, y: -end + tip * 0.62 - slant), tangent2End: CGPoint(x: root, y: 0), radius: corner)
        path.addLine(to: CGPoint(x: root, y: 0))
        path.addLine(to: CGPoint(x: 0, y: radius * 0.12))
        path.closeSubpath()
        return path.applying(CGAffineTransform(rotationAngle: ray.turn * .pi / 180))
    }

    /// A soft light behind it, brighter while you talk.
    private func glow(_ context: GraphicsContext, _ radius: CGFloat) {
        let strength = 0.13 + 0.02 * breath + 0.3 * level + (cheer < Self.joy ? 0.35 * exp(-cheer * 3.2) : 0), far = radius * (1.42 + 0.16 * level)
        context.fill(Path(ellipseIn: CGRect(x: -far, y: -far, width: far * 2, height: far * 2)),
                     with: .radialGradient(Gradient(stops: [(1, 0), (0.45, 0.45), (0.12, 0.76), (0, 1)].map { .init(color: Self.main.opacity(strength * $0.0), location: $0.1) }), center: .zero, startRadius: 0, endRadius: far))
    }

    /// After a good try, the mark itself goes out twice into the dark, like a sound.
    private func echo(_ context: GraphicsContext, _ mark: Path) {
        for wait in [0.0, 0.16] {
            let age = min(1, max(0, (cheer - wait) / (Self.joy - 0.16))), grown = 1 + 0.5 * (1 - pow(1 - age, 2.6))
            context.fill(mark.applying(CGAffineTransform(scaleX: grown, y: grown)), with: .color(Self.light.opacity(0.26 * pow(1 - age, 1.6) * min(1, age * 12))))
        }
    }
}

/// The burst with everything that happens on the page. Between two looks at the microphone it moves on softly.
struct LivingBurst: View {
    let level: Double, tries: Int
    var isWorking = false
    @State private var voice = Follower()
    @State private var cheeredAt = -Double.infinity
    @Environment(\.accessibilityReduceMotion) private var isCalm

    var body: some View {
        if isCalm { BigBurst(time: 0, level: level * 0.4) } else {
            TimelineView(.animation(minimumInterval: 1 / 60)) { moment in
                let now = moment.date.timeIntervalSinceReferenceDate
                BigBurst(time: now, level: voice.level(level, at: now), cheer: now - cheeredAt, isWorking: isWorking)
            }
            .onChange(of: tries) { old, new in if new > old { cheeredAt = Date.now.timeIntervalSinceReferenceDate } }
        }
    }
}

/// Rises fast and falls slowly.
private final class Follower {
    private var level = 0.0, last = 0.0
    func level(_ goal: Double, at time: Double) -> Double {
        level += (goal - level) * (1 - exp(-min(0.1, max(0, time - last)) * (goal > level ? 20 : 6)))
        last = time
        return level
    }
}
