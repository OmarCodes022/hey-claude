import SwiftUI

/// Five bars that move like a voice.
struct VoiceMark: View {
    let time: Double
    var size: CGFloat = 64
    private static let heights: [CGFloat] = [16, 34, 54, 34, 16]

    var body: some View {
        HStack(spacing: size * 5 / 64) {
            ForEach(Self.heights.indices, id: \.self) { index in
                Capsule().frame(width: size * 7 / 64, height: size * Self.heights[index] / 64 * (0.83 + 0.17 * sin(time * 4.2 - Double(index) * 0.9)))
            }
        }
        .foregroundStyle(orange).frame(width: size, height: size).accessibilityHidden(true)
    }
}

/// The first page: what it is, and how one talks with it.
struct Welcome: View {
    @ObservedObject var model: Model
    @Environment(\.accessibilityReduceMotion) private var isCalm

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            HStack(alignment: .center, spacing: 30) {
                promise.frame(maxWidth: .infinity, alignment: .leading)
                Example().frame(width: 292)
            }
            Spacer(minLength: 0)
            HStack {
                Text("Takes a few minutes to set up").font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.55))
                Spacer()
                Push(title: "Get started", kind: .main) { model.step += 1 }
            }
        }
        .padding(.horizontal, 34).padding(.bottom, 24)
    }

    private var promise: some View {
        VStack(alignment: .leading, spacing: 0) {
            TimelineView(.animation(minimumInterval: 1 / 30, paused: isCalm)) { VoiceMark(time: isCalm ? 0 : $0.date.timeIntervalSinceReferenceDate) }
            Text("Your Mac,\nhands-free.").font(.system(size: 32, weight: .bold)).foregroundStyle(.white).padding(.top, 18)
            Text("Say \u{201C}Claude\u{201D}, then ask. It works in your apps, files and browser, and tells you when it\u{2019}s done.")
                .font(.system(size: 14)).lineSpacing(3).foregroundStyle(.white.opacity(0.66)).fixedSize(horizontal: false, vertical: true).padding(.top, 12)
            HStack(spacing: 7) { Image(systemName: "lock.fill"); Text("No sound is sent before it hears its name") }
                .font(.system(size: 12)).foregroundStyle(.white.opacity(0.55)).padding(.top, 18)
        }
    }
}

/// One short talk, as it really goes.
private struct Example: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            yours("Claude")
            HStack(spacing: 7) { Image(systemName: "bell.fill"); Text("A short sound: it listens") }.font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.55))
            yours("Play some music, and tell me what\u{2019}s on today")
            bubble("Music is on. You have one call today, at four.", orange, Color(red: 0.16, green: 0.07, blue: 0.04))
        }
        .padding(17).background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }

    private func yours(_ text: String) -> some View { bubble(text, .white.opacity(0.13), .white.opacity(0.95)).frame(maxWidth: .infinity, alignment: .trailing) }

    private func bubble(_ text: String, _ color: Color, _ ink: Color) -> some View {
        Text(text).font(.system(size: 13)).foregroundStyle(ink).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 12).padding(.vertical, 8).background(color, in: RoundedRectangle(cornerRadius: 13))
    }
}
