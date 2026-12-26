import SwiftUI

/// The last second of a voice, as loud as the microphone really heard it.
struct Trail {
    private static let step = 0.04
    private var levels = [Double](repeating: 0, count: 40)
    private var newest = 0.0
    private var goal = 0.0
    private var now = 0.0

    mutating func hear(_ level: Double) { goal = level }

    /// Call this often. It rises fast and falls slowly, like a light behind the voice.
    mutating func move(to time: Double) {
        if now == 0 || time - now > 1 { now = time }
        while now + Self.step <= time {
            now += Self.step
            newest += (goal - newest) * (goal > newest ? 0.55 : 0.18)
            levels.removeLast()
            levels.insert(newest, at: 0)
        }
    }

    var level: Double { newest }

    /// How loud it was some seconds ago.
    func level(ago seconds: Double, at time: Double) -> Double {
        let place = max(0, (seconds + time - now) / Self.step), index = Int(place)
        guard index + 1 < levels.count else { return 0 }
        return levels[index] + (levels[index + 1] - levels[index]) * (place - Double(index))
    }
}

/// Your voice, coming out of the middle and running to both sides. A row of dots means it hears nothing. Before it can hear
/// you, the dots light up from left to right, and the voice starts when all of them are lit.
struct Wave: View {
    let trail: Trail
    let time: Double
    var ready = 1.0
    var flash = 0.0  // the moment it can hear you

    private static let side = 15  // bars to each side of the middle one
    private static let gap: CGFloat = 5.2

    var body: some View {
        Canvas { context, size in
            for index in -Self.side...Self.side {
                let away = Double(abs(index)), place = away / Double(Self.side)
                if ready < 1 {
                    let lit = min(1, max(0, ready * Double(Self.side * 2 + 1) - Double(index + Self.side))), wide = 3 + lit
                    let dot = CGRect(x: size.width / 2 + CGFloat(index) * Self.gap - wide / 2, y: (size.height - wide) / 2, width: wide, height: wide)
                    context.fill(Path(ellipseIn: dot), with: .color(lit > 0 ? orange.opacity(0.25 + 0.65 * lit) : .white.opacity(0.16)))
                    continue
                }
                let level = pow(trail.level(ago: away * 0.032, at: time), 0.7) * (1 - place * place * 0.7)
                let shimmer = 0.5 + 0.5 * sin(time * 2.4 - away * 0.55)  // it breathes while you are quiet
                let height = 3 + 7 * flash * exp(-away * 0.12) + (size.height - 3) * level * (0.72 + 0.28 * sin(Double(index) * 2.7 + time * 9))
                let bar = CGRect(x: size.width / 2 + CGFloat(index) * Self.gap - 1.6, y: (size.height - height) / 2, width: 3.4, height: height)
                let strength = max(level * 2.2, 0.22 + 0.2 * shimmer, flash) * (1 - place * 0.3)
                context.fill(Path(roundedRect: bar, cornerRadius: 1.6), with: .color(Color.glow(place).opacity(min(1, strength))))
            }
        }
        .frame(width: CGFloat(Self.side * 2 + 1) * Self.gap, height: 30)
    }
}

extension Color {
    /// From almost white in the middle to orange at the sides.
    static func glow(_ place: Double) -> Color {
        Color(red: 1 - 0.15 * place, green: 0.86 - 0.39 * place, blue: 0.76 - 0.42 * place)
    }
}
