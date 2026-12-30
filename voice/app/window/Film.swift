import SwiftUI

/// The picture of the first page: somebody asks from an armchair, then it moves in to the computer, where the pop-up listens, works and
/// answers. Six requests, one after the other. Everything follows from the time, so every moment can be looked at.
struct Film: View {
    @Environment(\.accessibilityReduceMotion) private var isCalm
    @State var began = Date.now

    var body: some View {
        Group {
            if isCalm { FilmFrame(time: Request.length - 0.01, isStill: true) } else {
                TimelineView(.animation(minimumInterval: 1 / 60)) { FilmFrame(time: max(0, $0.date.timeIntervalSince(began))) }
            }
        }
        .accessibilityElement().accessibilityAddTraits(.isImage)
        .accessibilityLabel(shown("You ask from an armchair, then the picture moves in to the computer, where the Claude bubble listens and does the work"))
    }
}

struct FilmFrame: View {
    let time: Double
    var isStill = false  // for people who do not want motion
    static let size = CGSize(width: 680, height: 352)
    private static let screen = CGRect(x: 463, y: 117, width: 182, height: 94)  // of the computer in the room
    private static let slow = UnitCurve.bezier(startControlPoint: UnitPoint(x: 0.6, y: 0), endControlPoint: UnitPoint(x: 0.2, y: 1))

    var body: some View {
        let number = Int(time / Request.length), at = time - Double(number) * Request.length
        let near = at < Request.goes ? (number == 0 ? 0 : 1 - Self.slow.value(at: min(1, at / 1.1))) : Self.slow.value(at: min(1, (at - Request.goes) / 1.1))
        // What one sees goes from the whole room to the screen of the computer.
        let left = Self.screen.minX * near, top = Self.screen.minY * near
        let wide = Self.size.width / (Self.size.width + (Self.screen.width - Self.size.width) * near), high = Self.size.height / (Self.size.height + (Self.screen.height - Self.size.height) * near)
        ZStack(alignment: .topLeading) {
            Canvas { context, _ in
                context.scaleBy(x: wide, y: high)
                context.translateBy(x: -left, y: -top)
                Room.draw(&context, time: isStill ? 0 : time, at: at, asked: Request.all[number % Request.all.count].asked.text)
            }
            Desktop(number: number, at: at, time: isStill ? 0 : time)
                .scaleEffect(x: Self.screen.width * wide / Self.size.width, y: Self.screen.height * high / Self.size.height, anchor: .topLeading)
                .offset(x: (Self.screen.minX - left) * wide, y: (Self.screen.minY - top) * high)
        }
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading).clipped()
    }
}

/// One request, and what one sees of it on the computer.
struct Request {
    enum Kind { case day, message, downloads, films, code, photos }
    let kind: Kind, asked: Phrase, answer: Phrase, window: Phrase
    var spoken: String { asked.text.prefix(1).uppercased() + asked.text.dropFirst() }

    /// Seconds from the beginning of a request: the picture moves in, Claude works, and it is done.
    static let goes = 2.4, works = 4.7, done = 6.2, length = 9.6
    static let all = [
        Request(kind: .day, asked: "what\u{2019}s on today?", answer: "Lunch with Sam at one, and a call at four.", window: "Calendar"),
        Request(kind: .message, asked: "tell Sam I\u{2019}m ten minutes late", answer: "Done. Sam knows.", window: "Messages"),
        Request(kind: .downloads, asked: "sort my downloads", answer: "All 84, in five folders.", window: "Downloads"),
        Request(kind: .films, asked: "find a film for tonight", answer: "Three good ones are up.", window: "Films"),
        Request(kind: .code, asked: "fix the failing test", answer: "It\u{2019}s fixed. All 12 tests pass.", window: "website"),
        Request(kind: .photos, asked: "put today\u{2019}s photos in Beach", answer: "Done. 24 photos, all in Beach.", window: "Files"),
    ]
}

/// The room with the armchair, the lamp and the computer.
private enum Room {
    static func draw(_ context: inout GraphicsContext, time: Double, at: Double, asked: String) {
        func fill(_ path: Path, _ color: UInt32, _ opacity: Double = 1) { context.fill(path, with: .color(Color(hex: color).opacity(opacity))) }
        func line(_ color: UInt32, _ width: CGFloat, _ parts: [(CGFloat, CGFloat, CGFloat, CGFloat)]) {
            let path = Path { path in parts.forEach { path.move(to: CGPoint(x: $0.0, y: $0.1)); path.addLine(to: CGPoint(x: $0.2, y: $0.3)) } }
            context.stroke(path, with: .color(Color(hex: color)), style: StrokeStyle(lineWidth: width, lineCap: .round))
        }
        func shape(_ points: [(CGFloat, CGFloat)]) -> Path { Path { $0.addLines(points.map { CGPoint(x: $0.0, y: $0.1) }); $0.closeSubpath() } }
        fill(Path(CGRect(x: 0, y: 0, width: 680, height: 286)), 0x30211F)
        fill(Path(CGRect(x: 0, y: 286, width: 680, height: 66)), 0x1C1716)
        fill(shape([(58, 92), (14, 286), (236, 286), (112, 92)]), 0xFFB877, 0.13)
        fill(shape([(62, 62), (108, 62), (122, 94), (48, 94)]), 0xFFC78D)
        line(0x74544A, 5, [(85, 94, 85, 288), (66, 289, 104, 289)])
        fill(Path(ellipseIn: CGRect(x: 78, y: 283, width: 224, height: 18)), 0x120E0D, 0.55)
        Logo.draw(&context, in: CGRect(x: 112, y: 128, width: 168, height: 168), time: time)
        line(0x79574B, 8, [(450, 240, 664, 240), (470, 240, 470, 288), (644, 240, 644, 288)])
        fill(Path(roundedRect: CGRect(x: 456, y: 110, width: 196, height: 108), cornerRadius: 8, style: .circular), 0x0F0C0C)
        line(0x0F0C0C, 7, [(554, 218, 554, 232), (532, 233, 576, 233)])
        guard at < Request.goes + 0.4 else { return }
        waves(context, at)
        var bubble = context
        bubble.opacity = 1 - max(0, (at - Request.goes) / 0.4)
        bubble.fill(Path(roundedRect: CGRect(x: 128, y: 54, width: 318, height: 42), cornerRadius: 21, style: .circular), with: .color(.white))
        bubble.fill(shape([(190, 92), (194, 110), (210, 94)]), with: .color(.white))
        bubble.draw(Text("Claude, " + asked).font(.system(size: 16, weight: .semibold)).foregroundStyle(Color(hex: 0x2A1A16)), at: CGPoint(x: 287, y: 75))
    }

    /// The voice, on its way to the computer.
    private static func waves(_ context: GraphicsContext, _ at: Double) {
        for (index, wave) in [(298.0, 184.0, 12.0, 40.0), (336, 176, 17, 56), (376, 168, 22, 72), (418, 160, 27, 88)].enumerated() {
            let age = (at - Double(index) * 0.2) / 0.9
            guard age > 0, age < 1 else { continue }
            let strength = age < 0.4 ? age / 0.4 : (1 - age) / 0.6
            let path = Path { $0.move(to: CGPoint(x: wave.0, y: wave.1)); $0.addQuadCurve(to: CGPoint(x: wave.0, y: wave.1 + wave.3), control: CGPoint(x: wave.0 + wave.2, y: wave.1 + wave.3 / 2)) }
            context.stroke(path, with: .color(Color(hex: 0xFFAB7D).opacity(0.9 * Logo.swing(strength, every: 1))), style: StrokeStyle(lineWidth: 4, lineCap: .round))
        }
    }
}

/// The screen of that computer, once one is close to it.
private struct Desktop: View {
    let number: Int, at: Double, time: Double

    var body: some View {
        let last = Request.all.count - 1, index = number % Request.all.count, change = min(1, at / 0.35)
        ZStack(alignment: .topLeading) {
            LinearGradient(stops: [.init(color: Color(hex: 0x2B3766), location: 0), .init(color: Color(hex: 0x67507F), location: 0.62), .init(color: Color(hex: 0xA26A7B), location: 1)], startPoint: .top, endPoint: .bottom)
            Ellipse().fill(Color(hex: 0x3B355C)).frame(width: 520, height: 200).offset(x: -90, y: 272)
            Ellipse().fill(Color(hex: 0x282747)).frame(width: 560, height: 200).offset(x: 240, y: 288)
            if number > 0, change < 1 { RequestView(request: Request.all[index == 0 ? last : index - 1], since: 9).opacity(1 - change) }
            RequestView(request: Request.all[index], since: at - Request.done).opacity(number == 0 ? 1 : change)
            Logo(time: time, size: 84).offset(x: 5, y: 256)
            Bubble(answer: Request.all[index].answer.text, at: at, time: time).offset(x: 125, y: 272)
        }
        .frame(width: FilmFrame.size.width, height: FilmFrame.size.height, alignment: .topLeading).clipped()
    }
}

/// The pop-up, a bit simpler than the real one.
private struct Bubble: View {
    let answer: String, at: Double, time: Double

    var body: some View {
        let hears = at < Request.works, isDone = at >= Request.done, lit = hears ? 1 : max(0, 1 - (at - Request.works) / 0.3)
        let voice = hears ? 0.35 + 0.3 * Logo.swing(time, every: 0.31) * Logo.swing(time + 0.2, every: 0.83) : 0
        HStack(spacing: 14) {
            Burst(state: hears ? .listening : isDone ? .speaking : .working, level: voice, time: time)
            VStack(alignment: .leading, spacing: 4) {
                Text(hears ? shown("I hear you") : isDone ? answer : shown("Working")).font(.system(size: 14.5, weight: .semibold)).foregroundStyle(.white)
                if hears { wave }
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, 12).padding(.trailing, 20).frame(width: 430, height: 62)
        .background(Capsule().fill(Color(hex: 0x161413)).shadow(color: Color(hex: 0xDD7B57).opacity(0.5 * lit), radius: 13))
        .overlay(Capsule().strokeBorder(Color(hex: 0x35302D), lineWidth: 3))
        .overlay(Capsule().strokeBorder(Color(hex: 0xDD7B57).opacity(lit), lineWidth: 3))
    }

    private var wave: some View {
        HStack(spacing: 3) {
            ForEach(1..<35, id: \.self) { index in
                let (height, pace) = index % 4 == 1 ? (6.4, 0.9) : index % 3 == 0 ? (9.6, 0.5) : (16, 0.7)
                Capsule().fill(Color(hex: 0xF0B69D)).frame(width: 3, height: height * (time == 0 ? 0.8 : 0.5 + 0.58 * Logo.swing(time + Double(index) * 0.013, every: pace)))
            }
        }
        .frame(height: 16)
    }
}
