import AppKit
import SwiftUI

/// Draws the icon and the pictures of the documentation. See pictures.sh.
@MainActor func save(_ view: some View, _ file: String, scale: CGFloat = 2) {
    let renderer = ImageRenderer(content: view.environment(\.colorScheme, .dark))
    renderer.scale = scale
    try! NSBitmapImageRep(cgImage: renderer.cgImage!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: file + ".png"))
}

/// The armchair in the light of the lamp, on the usual shape and with the usual margin of an icon. Small ones have no margin to give away.
struct Icon: View {
    let size: CGFloat
    var body: some View {
        let plate = size * (size < 64 ? 0.94 : 0.8047), shape = RoundedRectangle(cornerRadius: plate * 0.225, style: .continuous)
        ZStack {
            shape.fill(LinearGradient(colors: [Color(hex: 0x4A322D), Color(hex: 0x241917)], startPoint: .top, endPoint: .bottom))
                .overlay(shape.fill(RadialGradient(colors: [Color(hex: 0xFFB877).opacity(0.42), .clear], center: UnitPoint(x: 0.5, y: 0.36), startRadius: 0, endRadius: plate * 0.58)))
                .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.22), .white.opacity(0.03)], startPoint: .top, endPoint: .bottom), lineWidth: size < 64 ? 0 : size / 256))
                .frame(width: plate, height: plate)
                .shadow(color: .black.opacity(size < 64 ? 0 : 0.35), radius: size * 0.012, y: size * 0.01)
            Ellipse().fill(.black.opacity(0.4)).frame(width: plate * 0.74, height: plate * 0.06).blur(radius: plate * 0.018).offset(y: plate * 0.335)
            Logo(time: 0, size: plate * (size < 64 ? 0.86 : 0.76)).offset(y: -plate * 0.01)
        }
        .frame(width: size, height: size)
    }
}

/// A quiet evening sky, so that the pop-up is what you see.
struct Sky: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x2B3766), Color(hex: 0x67507F), Color(hex: 0xA26A7B)], startPoint: .top, endPoint: .bottom)
            Canvas { context, size in
                for (index, hill) in [(0.72, 1.0, 0x4B4270), (0.8, 1.7, 0x3B355C), (0.89, 2.3, 0x282747)].enumerated() {
                    let path = Path { path in
                        path.move(to: CGPoint(x: 0, y: size.height))
                        for x in stride(from: 0.0, through: size.width + 4, by: 4) { path.addLine(to: CGPoint(x: x, y: size.height * hill.0 + 24 * sin(x / size.width * 6.3 * hill.1 + Double(index) * 2))) }
                        path.addLine(to: CGPoint(x: size.width, y: size.height))
                        path.closeSubpath()
                    }
                    context.fill(path, with: .color(Color(hex: UInt32(hill.2))))
                }
            }
        }
    }
}

@MainActor func pill(_ state: Popup.State, _ text: String = "", after: Double = 3, _ set: (Popup) -> Void = { _ in }) -> some View {
    let popup = Popup()
    popup.show(state, text)
    set(popup)
    return Pill(popup: popup, time: popup.changedAt + after)
}
@MainActor func hears(_ popup: Popup) { popup.hears = true }
@MainActor func talks(_ popup: Popup) {
    (popup.hears, popup.isVoice) = (true, true)
    for index in 0..<60 { popup.trail.hear(0.45 + 0.45 * sin(Double(index) * 0.55) * cos(Double(index) * 0.21)); popup.trail.move(to: popup.changedAt + 0.62 + Double(index) * 0.04) }
}
@MainActor func step(_ words: String, _ view: some View, wide: CGFloat = 250) -> some View {
    HStack(spacing: 26) {
        Text(words).font(.system(size: 17, weight: .semibold)).foregroundStyle(.white).multilineTextAlignment(.trailing).shadow(color: .black.opacity(0.35), radius: 6).frame(width: wide, alignment: .trailing)
        view.frame(width: 540, alignment: .leading)
    }
}

MainActor.assumeIsolated {
    _ = NSApplication.shared
    let icons = CommandLine.arguments[1], images = CommandLine.arguments[2]
    for size in [16, 32, 128, 256, 512] {
        save(Icon(size: CGFloat(size)), "\(icons)/icon_\(size)x\(size)", scale: 1)
        save(Icon(size: CGFloat(size)), "\(icons)/icon_\(size)x\(size)@2x")
    }
    save(Icon(size: 256), "\(images)/icon", scale: 1)
    save(HStack(spacing: 14) { ForEach([1.05, 8], id: \.self) { FilmFrame(time: $0).clipShape(RoundedRectangle(cornerRadius: 14)) } }.scaleEffect(0.72).frame(width: 990, height: 254), "\(images)/first-page")
    let ask = "What\u{2019}s on my calendar today?", answer = "You have two things today: lunch with Sam at one, and a call at four."
    save(VStack(spacing: 22) {
        step("Say \u{201C}Claude\u{201D}", pill(.connecting, after: 1.1))
        step("Hear the sound, and talk", pill(.listening, after: 3, talks))
        step("It works", pill(.working, after: 0.7) { ($0.yours, $0.hasWork) = (ask, true) })
        step("It tells you", pill(.speaking, answer))
        step("Go on, or don\u{2019}t", pill(.following) { ($0.hears, $0.isFollowing, $0.timeLeft) = (true, true, 0.6) })
    }.padding(.vertical, 44).frame(width: 980).background(Sky()), "\(images)/a-request")
    let states: [(String, AnyView)] = [
        ("The call starts", AnyView(pill(.connecting, after: 1.1))),
        ("You talked before the sound", AnyView(pill(.connecting, "Wait for the sound", after: 1.8))),
        ("The sound: now it listens", AnyView(pill(.listening, after: 0.35, hears))),
        ("It waits. The edge is the time left", AnyView(pill(.listening, after: 3) { ($0.hears, $0.timeLeft) = (true, 0.55) })),
        ("It hears you", AnyView(pill(.listening, after: 3, talks))),
        ("You hold the key", AnyView(pill(.listening, after: 3) { talks($0); $0.isHeld = true })),
        ("It thinks", AnyView(pill(.thinking, after: 0.9) { $0.yours = "What is the capital of Peru?" })),
        ("It works", AnyView(pill(.working, after: 0.7) { ($0.yours, $0.hasWork) = ("Tell Sam I\u{2019}m ten minutes late", true) })),
        ("It asks you", AnyView(pill(.asking, "I need to change notes.txt. Is that fine?", hears))),
        ("It talks", AnyView(pill(.speaking, "The capital of Peru is Lima, on the Pacific coast."))),
        ("It is done, and you can go on", AnyView(pill(.following) { ($0.hears, $0.isFollowing, $0.timeLeft) = (true, true, 0.6) })),
        ("Everything ends", AnyView(pill(.stopped))),
    ]
    save(VStack(spacing: 18) { ForEach(states, id: \.0) { step($0.0, $0.1, wide: 290) } }.padding(.vertical, 40).frame(width: 1020).background(Sky()), "\(images)/every-state")
}
