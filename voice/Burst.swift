import SwiftUI

let orange = Color(red: 0.85, green: 0.47, blue: 0.34)

/// A hand-drawn orange burst. Its rays light up one by one until it can hear you, then it grows with your voice. While
/// thinking, a soft wave travels around it.
struct Burst: View {
    let state: Popup.State
    let level: Double
    let time: Double
    var progress = 1.0  // how many of its rays are lit, while a call starts

    private let lengths: [CGFloat] = [1, 0.8, 0.94, 0.76, 1, 0.84, 0.9, 0.78, 0.97, 0.82, 0.92, 0.79]

    var body: some View {
        ZStack {
            ForEach(lengths.indices, id: \.self) { index in
                Capsule()
                    .frame(width: 3.4, height: 15 * lengths[index] * stretch(index))
                    .offset(y: -8.5 * stretch(index))
                    .opacity(state == .connecting ? 0.18 + 0.82 * lit(index) : isWorking ? 0.45 + 0.55 * wave(index) : 1)
                    .rotationEffect(.degrees(Double(index) * 30 + turn))
            }
        }
        .foregroundStyle(orange)
        .frame(width: 40, height: 40)
    }

    private var isWorking: Bool { state == .thinking || state == .working || state == .stopping }

    private func lit(_ index: Int) -> Double { min(1, max(0, progress * 12 - Double(index))) }
    private var turn: Double { isWorking ? time * 9 : 0 }

    /// 1 for the ray the wave is on, fading to 0 behind it. One trip around takes 2.6 seconds.
    private func wave(_ index: Int) -> Double {
        let position = (time / 2.6).truncatingRemainder(dividingBy: 1) * 12
        let behind = (position - Double(index) + 12).truncatingRemainder(dividingBy: 12)
        return max(exp(-behind / 2.8), exp(-(12 - behind) / 0.7))
    }

    private func stretch(_ index: Int) -> CGFloat {
        switch state {
        case .listening: 0.78 + level * 0.42 + 0.04 * sin(time * 3 + Double(index))
        case .connecting: 0.6 + 0.2 * lit(index)
        case .thinking, .working, .stopping: 0.62 + 0.46 * wave(index)
        case .speaking: 0.8 + 0.1 * sin(time * 5 + Double(index) * 1.7) + level * 0.35  // its own voice, as the room hears it
        case .asking: 0.9 + 0.08 * sin(time * 2.5)
        default: 0.7
        }
    }
}
