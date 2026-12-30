import SwiftUI

/// What you see. Everything that moves means something: the wave is your voice, and the bright edge is the time you have left
/// to start talking. No bright edge, no ears.
struct Pill: View {
    @ObservedObject var popup: Popup
    let time: Double
    @Environment(\.accessibilityReduceMotion) private var isCalm

    private static let shape = RoundedRectangle(cornerRadius: 30, style: .continuous)

    var body: some View {
        HStack(spacing: isSmall ? 0 : 12) {
            Burst(state: popup.state, level: popup.trail.level, time: isCalm ? 0 : time)
                .scaleEffect(1 + (popup.state == .listening ? 0.45 * exp(-age * 7) : 0))
                .background(ding)
            content
                .id(popup.state == .connecting ? .listening : popup.state)  // the dots become the voice
                .transition(.blurReplace)
            if !buttons.isEmpty { HStack(spacing: 6) { ForEach(buttons, id: \.self) { PillButton(kind: $0, key: popup.isExpanded ? key(for: $0) : nil, press: popup.press) } }.transition(.opacity.animation(.easeOut(duration: 0.08))) }  // gone before the pill gets smaller
        }
        .padding(.leading, isSmall ? 4 : 12)
        .padding(.trailing, isSmall ? 16 : buttons.isEmpty ? 22 : 12)
        .padding(.vertical, isSmall ? 0 : 10)
        .background { Self.shape.fill(Color(white: 0.07).opacity(0.95)).overlay(light).clipShape(Self.shape) }
        .overlay(Self.shape.strokeBorder(.white.opacity(popup.isExpanded ? 0.28 : 0.13), lineWidth: 1))
        .overlay(edge)
        .overlay(touch.clipShape(Self.shape))
        .shadow(color: orange.opacity(isSmall ? 0 : isLit ? 0.28 + 0.5 * popup.trail.level : 0), radius: 16 + 18 * popup.trail.level)
        .shadow(color: .black.opacity(0.4), radius: 14, y: 6)
        .contentShape(Self.shape)
        .gesture(SpatialTapGesture().onEnded { popup.touch(at: $0.location) })
        .scaleEffect(1 + (popup.isExpanded ? 0.015 : 0) - 0.03 * exp(-touchAge * 9))
        .frame(maxWidth: 600)
    }

    private var age: Double { max(0, time - popup.changedAt) }
    private var touchAge: Double { max(0, time - popup.touchedAt) }
    private var isLit: Bool { popup.hears && popup.state != .connecting }
    /// It would still hear you, but you need not say anything. So it steps back, until you talk or come here with the mouse.
    private var isSmall: Bool { popup.state == .following && !popup.isExpanded }

    /// Fills up while a call starts: fast at first, then slower, and never full before it is ready. It usually takes 3 seconds.
    private var progress: Double { popup.state == .connecting ? 0.94 * (1 - exp(-age / 1.3)) : 1 }

    // Light

    /// Around the pill: how long you still have to start talking.
    private var edge: some View {
        let part = isLit ? popup.timeLeft : 0
        let colors = [orange, Color.glow(0.35), orange, Color(red: 1, green: 0.36, blue: 0.3), orange]
        return Rim().trim(from: 0, to: part)
            .stroke(AngularGradient(colors: colors, center: .center, angle: .degrees(isCalm ? 0 : time * 70)),
                    style: StrokeStyle(lineWidth: isSmall ? 1.2 : 2 + 1.5 * (isLit ? popup.trail.level : 0), lineCap: .round))
            .opacity(isSmall ? 0.7 : 1)
    }

    /// A soft light from the side of the burst, that follows the voice.
    private var light: some View {
        RadialGradient(colors: [orange.opacity(isLit ? 0.2 + 0.4 * popup.trail.level : popup.state == .stopped ? 0 : 0.1), .clear],
                       center: .leading, startRadius: 0, endRadius: 190)
    }

    /// The sound, made visible: two rings that leave the burst.
    private var ding: some View {
        ForEach(0..<2, id: \.self) { index in
            let grown = min(1, max(0, (age - Double(index) * 0.13) / 0.75))
            Circle().stroke(Color.glow(0.4), lineWidth: 2 * (1 - grown)).scaleEffect(0.7 + 2.2 * grown)
                .opacity(popup.state == .listening && !popup.isFollowing ? (1 - grown) * 0.9 : 0)
        }
    }

    /// Where you clicked.
    private var touch: some View {
        Circle().fill(.white.opacity(0.22 * exp(-touchAge * 5))).frame(width: 60, height: 60).scaleEffect(0.3 + 9 * (1 - exp(-touchAge * 5)))
            .position(popup.touchedPoint).opacity(touchAge < 1 ? 1 : 0).allowsHitTesting(false)
    }

    // Words

    @ViewBuilder private var content: some View {
        switch popup.state {
        case .connecting, .listening:
            VStack(alignment: .leading, spacing: 1) {
                Text(title.text).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(title == "Listening" || popup.state == .connecting && popup.text.isEmpty ? 0.6 : 0.95))
                    .contentTransition(.opacity)
                Wave(trail: popup.trail, time: isCalm ? 0 : time, ready: progress, flash: popup.state == .listening && !popup.isFollowing ? exp(-age * 2.2) : 0)
            }
        case .following:
            VStack(alignment: .leading, spacing: 3) {
                if popup.isExpanded, !popup.text.isEmpty { words }
                Text(shown("Still listening")).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.5))
            }
        case .thinking, .working:
            VStack(alignment: .leading, spacing: 2) {
                Shimmer(text: popup.state == .thinking ? shown("Thinking") : popup.doing.isEmpty ? shown("Working") : popup.doing, time: isCalm ? 0 : time, widest: popup.state == .working ? 260 : nil)
                if !popup.yours.isEmpty {
                    Text(shown("\u{201C}\(popup.yours)\u{201D}")).font(.system(size: 12)).foregroundStyle(.white.opacity(0.5))
                        .lineLimit(popup.isExpanded ? 6 : 1).frame(maxWidth: 260, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(width: popup.state == .thinking ? Phrase.language == "fr" ? 332 : 318 : 260, alignment: .leading)  // both pills are as wide, so nothing jumps
        case .speaking where popup.text.isEmpty:
            VStack(alignment: .leading, spacing: 2) {
                Shimmer(text: shown("Talking"), time: isCalm ? 0 : time)
                hint
            }
        case .stopping: Shimmer(text: shown("Stopping"), time: isCalm ? 0 : time)
        case .stopped: Label(shown("Stopped"), systemImage: "checkmark").font(.system(size: 15, weight: .semibold)).foregroundStyle(.white.opacity(0.9))
        default:
            VStack(alignment: .leading, spacing: 3) {
                if popup.isExpanded, isLong { ScrollView { words }.defaultScrollAnchor(popup.state == .speaking ? .bottom : .top).frame(height: 400) } else { words.lineLimit(popup.isExpanded ? nil : popup.state == .asking ? 8 : 3) }
                if popup.state == .speaking { hint }
            }
        }
    }

    private var title: Phrase {
        if popup.state == .connecting { return popup.text.isEmpty ? "Getting ready" : Phrase(said: popup.text) }
        if popup.isHeld { return popup.hears ? "Listening. Let go to send" : "Not yet" }
        if popup.isTaken { return "Got it" }
        return popup.isVoice || popup.hasSpoken ? "I hear you" : age < 2 && !popup.isFollowing ? "Go ahead" : "Listening"
    }

    /// More than the panel is high: many short lines count too.
    private var isLong: Bool { popup.text.split(separator: "\n", omittingEmptySubsequences: false).reduce(0) { $0 + 1 + $1.count / 45 } > 20 }

    private var hint: some View {
        Text(popup.hint).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.5))
    }

    private var words: some View {
        Text(popup.text).font(.system(size: 15, weight: .medium)).foregroundStyle(.white.opacity(0.95)).fixedSize(horizontal: false, vertical: true)
            .frame(width: (popup.state == .speaking || popup.state == .following) && popup.text.count > 60 ? 400 : nil, alignment: .leading)  // steady while words come in
    }

    // Buttons

    /// Dismiss leaves the work alone. Stop is only there when something can be stopped.
    private var buttons: [Popup.Button] {
        switch popup.state {
        case .connecting, .listening: [.dismiss]
        case .thinking: [.dismiss]
        case .speaking: popup.hasWork ? [.dismiss, .stop] : [.dismiss]
        case .working: [.dismiss, .stop]
        case .following: popup.isExpanded ? popup.hasWork ? [.dismiss, .stop] : [.dismiss] : []
        case .asking: [.no, .yes]
        case .note: popup.more == .update ? [.skip, .later, .update] : [popup.more, .dismiss].compactMap { $0 }
        default: []
        }
    }

    private func key(for button: Popup.Button) -> String? {
        button == .dismiss && (popup.state == .working || popup.state == .note) ? nil : popup.keys[button]  // you need it elsewhere then
    }
}

/// Words with a light passing over them, while you have to wait.
private struct Shimmer: View {
    let text: String
    let time: Double
    var widest: CGFloat?  // what does not fit ends with dots, and not under the buttons

    var body: some View {
        let place = (time / 1.7).truncatingRemainder(dividingBy: 1) * 1.8 - 0.4
        Text(text).font(.system(size: 15, weight: .medium)).lineLimit(1).fixedSize(horizontal: widest == nil, vertical: true).frame(minWidth: 84, maxWidth: widest, alignment: .leading)
            .foregroundStyle(LinearGradient(stops: [.init(color: .white.opacity(0.5), location: 0), .init(color: .white.opacity(0.5), location: min(1, max(0, place - 0.22))),
                                                    .init(color: .white, location: min(1, max(0, place))), .init(color: .white.opacity(0.5), location: min(1, max(0, place + 0.22)))],
                                            startPoint: .leading, endPoint: .trailing))
    }
}

/// The edge of the pill, drawn clockwise from the middle of the top.
private struct Rim: Shape {
    func path(in rect: CGRect) -> Path {
        let area = rect.insetBy(dx: 1, dy: 1), corner = min(29, area.height / 2)
        let points = [CGPoint(x: area.maxX, y: area.minY), CGPoint(x: area.maxX, y: area.maxY),
                      CGPoint(x: area.minX, y: area.maxY), CGPoint(x: area.minX, y: area.minY)]
        var path = Path()
        path.move(to: CGPoint(x: area.midX, y: area.minY))
        for (index, point) in points.enumerated() { path.addArc(tangent1End: point, tangent2End: points[(index + 1) % 4], radius: corner) }
        path.closeSubpath()
        return path
    }
}

/// Grows a little under the mouse, and gives way when pressed.
private struct PillButton: View {
    let kind: Popup.Button
    let key: String?
    let press: (Popup.Button) -> Void
    @State private var isHovered = false

    private var color: Color {
        switch kind {
        case .yes, .show, .signIn, .open, .update: orange
        case .stop: Color(red: 0.86, green: 0.25, blue: 0.22).opacity(isHovered ? 1 : 0.55)
        default: .white.opacity(isHovered ? 0.26 : 0.13)
        }
    }

    var body: some View {
        SwiftUI.Button { press(kind) } label: {
            HStack(spacing: 5) {
                Text(kind.words.text)
                if let key { Text(key).opacity(0.75) }
            }
            .font(.system(size: 12, weight: .semibold)).fixedSize().foregroundStyle(.white.opacity(0.95))
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(Capsule().fill(color))
            .contentShape(Capsule())
        }
        .buttonStyle(Press())
        .scaleEffect(isHovered ? 1.06 : 1)
        .animation(.spring(duration: 0.2, bounce: 0.4), value: isHovered)
        .onHover { isHovered = $0 }
    }

    private struct Press: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.scaleEffect(configuration.isPressed ? 0.9 : 1).brightness(configuration.isPressed ? 0.15 : 0)
                .animation(.spring(duration: 0.15, bounce: 0.5), value: configuration.isPressed)
        }
    }
}
