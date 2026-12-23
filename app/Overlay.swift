import SwiftUI

/// What the pop-up shows. The Python side decides, this only draws.
final class OverlayModel: ObservableObject {
    @Published var state = "idle"
    @Published var text = ""
    @Published var card = Card()
    @Published var more = false  // work or another message is behind this one
    @Published var level: CGFloat = 0
    @Published var expanded = false
    var pillFrame = CGRect.zero
    var press: (String) -> Void = { _ in }
}

let orange = Color(red: 0.85, green: 0.47, blue: 0.34)

/// A hand-drawn orange burst. It grows with your voice, and while thinking a soft wave travels around it.
struct Burst: View {
    let state: String
    let level: CGFloat
    let time: Double

    private let lengths: [CGFloat] = [1, 0.8, 0.94, 0.76, 1, 0.84, 0.9, 0.78, 0.97, 0.82, 0.92, 0.79]

    var body: some View {
        ZStack {
            ForEach(lengths.indices, id: \.self) { index in
                Capsule()
                    .frame(width: 3.4, height: 15 * lengths[index] * stretch(index))
                    .offset(y: -8.5 * stretch(index))
                    .opacity(isWorking ? 0.45 + 0.55 * wave(index) : 1)
                    .rotationEffect(.degrees(Double(index) * 30 + turn))
            }
        }
        .foregroundStyle(state == "cancelled" ? Color.gray : orange)
        .frame(width: 40, height: 40)
    }

    private var isWorking: Bool { ["thinking", "working"].contains(state) }
    private var turn: Double { isWorking ? time * 9 : 0 }

    /// 1 for the ray the wave is on, fading to 0 behind it. One trip around takes 2.6 seconds.
    private func wave(_ index: Int) -> Double {
        let position = (time / 2.6).truncatingRemainder(dividingBy: 1) * 12
        let behind = (position - Double(index) + 12).truncatingRemainder(dividingBy: 12)
        return max(exp(-behind / 2.8), exp(-(12 - behind) / 0.7))
    }

    private func stretch(_ index: Int) -> CGFloat {
        switch state {
        case "listening": 0.78 + level * 0.42 + 0.04 * sin(time * 3 + Double(index))
        case "thinking", "working": 0.62 + 0.46 * wave(index)
        case "speaking": 0.86 + 0.14 * sin(time * 5 + Double(index) * 1.7)
        case "asking": 0.9 + 0.08 * sin(time * 2.5)
        default: 0.7
        }
    }
}

struct Pill: View {
    let state: String
    let text: String
    let level: CGFloat
    let time: Double
    var card = Card()
    var more = false
    var expanded = false
    var press: (String) -> Void = { _ in }

    var body: some View {
        content
            .padding(.leading, 12)
            .padding(.trailing, buttons.isEmpty ? 22 : 12)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 30, style: .continuous).fill(Color(white: 0.09).opacity(0.94)))
            .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(orange.opacity(edge), lineWidth: 1))
            .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
            .frame(maxWidth: 600)
    }

    @ViewBuilder private var content: some View {
        switch state {
        case "song": SongCard(card: card, time: time)
        case "volume": VolumeCard(level: card.level)
        default: message
        }
    }

    private var message: some View {
        HStack(spacing: 12) {
            Burst(state: state, level: level, time: time)
            VStack(alignment: .leading, spacing: 3) {
                if expanded, text.count > 1000 {
                    ScrollView { words }.frame(height: 420)
                } else if expanded {
                    words
                } else {
                    words
                        .lineLimit(state == "asking" ? 4 : 3)
                        .truncationMode(state == "listening" ? .head : .tail)
                }
                if let hint {
                    Text(hint).font(.system(size: 11)).foregroundStyle(.white.opacity(0.45))
                }
            }
            HStack(spacing: 6) {
                ForEach(buttons, id: \.key) { button in
                    Button { press(button.key) } label: {
                        HStack(spacing: 5) {
                            Text(button.label)
                            if let shortcut = button.shortcut { Text(shortcut).opacity(0.5) }
                        }
                    }
                    .buttonStyle(PillButton(isMain: button.isMain))
                }
            }
            .padding(.leading, 4)
        }
    }

    private var words: some View {
        Text(title)
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(.white.opacity(text.isEmpty ? 0.6 : 0.95))
            .fixedSize(horizontal: false, vertical: true)
    }

    private var edge: Double { state == "cancelled" ? 0 : state == "asking" ? 0.9 : 0.35 + Double(level) * 0.4 }

    private var title: String {
        if !text.isEmpty { return text }
        switch state {
        case "listening": return "Listening"
        case "thinking": return "Thinking"
        case "cancelled": return "Cancelled"
        default: return ""
        }
    }

    /// The labels are also the words to say. Escape is always the one that ends the most.
    private var buttons: [(key: String, label: String, shortcut: String?, isMain: Bool)] {
        switch state {
        case "listening": text.isEmpty ? [("escape", "Cancel", "esc", false)]
            : [("escape", "Cancel", "esc", false), ("send", "Send", "\u{23CE}", true)]
        case "asking": [("no", "No", nil, false), ("yes", "Yes", nil, true)]
        case "speaking": more ? [("skip", "Stop", nil, false), ("escape", "Stop everything", "esc", false)]
            : [("escape", "Stop", "esc", false)]
        case "thinking": [("escape", "Stop", "esc", false)]
        case "working": [("escape", "Stop", nil, false)]
        default: []
        }
    }

    private var hint: String? {
        switch state {
        case "listening": more ? (text.isEmpty ? "Go on, I\u{2019}m listening" : "Sends by itself when you stop talking")
            : text.isEmpty ? "Go ahead" : "Say \u{201C}send\u{201D} when you are done"
        case "note": "Quiet while another app uses the mic"
        case "asking": "Say \u{201C}yes\u{201D} or \u{201C}no\u{201D}"
        default: nil
        }
    }
}

private struct PillButton: ButtonStyle {
    let isMain: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .fixedSize()
            .foregroundStyle(.white.opacity(isMain ? 1 : 0.8))
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Capsule().fill(isMain ? orange : Color.white.opacity(0.12)))
            .opacity(configuration.isPressed ? 0.6 : 1)
            .contentShape(Capsule())
    }
}

struct OverlayView: View {
    @ObservedObject var model: OverlayModel

    var body: some View {
        VStack {
            Spacer()
            if model.state != "idle" {
                TimelineView(.animation) { context in
                    Pill(state: model.state, text: model.text, level: model.level,
                         time: context.date.timeIntervalSinceReferenceDate, card: model.card, more: model.more, expanded: model.expanded, press: model.press)
                }
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { model.pillFrame = $0 }
                .transition(.scale(scale: 0.85, anchor: .bottom).combined(with: .opacity))
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.spring(duration: 0.3, bounce: 0.25), value: model.state)
        .animation(.spring(duration: 0.3, bounce: 0.15), value: model.expanded)
    }
}
