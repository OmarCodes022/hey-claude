import SwiftUI

/// What was asked, and the window in which it happens. since: seconds since Claude is done, and before that less than 0.
struct RequestView: View {
    let request: Request, since: Double

    var body: some View {
        ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 7) {
                Text(shown("You said")).font(.system(size: 13)).foregroundStyle(.white.opacity(0.85))
                Text(shown("\u{201C}\(request.spoken)\u{201D}")).font(.system(size: 21, weight: .semibold)).tracking(-0.3).lineSpacing(1).foregroundStyle(.white).fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: 200, alignment: .leading).offset(x: 20, y: 46)
            window.offset(x: 334, y: 44)
        }
        .frame(width: FilmFrame.size.width, height: FilmFrame.size.height, alignment: .topLeading)
    }

    private var isCode: Bool { request.kind == .code }

    private var window: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(request.window.text).font(.system(size: 12, weight: .semibold, design: isCode ? .monospaced : .default)).foregroundStyle(Color(hex: isCode ? 0xAAA3A0 : 0x645D59))
                .frame(maxWidth: .infinity).frame(height: 25)
            Rectangle().fill(Color(hex: isCode ? 0x353231 : 0xE3DEDA)).frame(height: 1)
            VStack(alignment: .leading, spacing: 0) { content }.font(.system(size: 13.5)).padding(.horizontal, 16).padding(.top, 11)
            Spacer(minLength: 0)
        }
        .foregroundStyle(Color(hex: isCode ? 0xECE8E5 : 0x1F1C1B)).frame(width: 326, height: 166)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(hex: isCode ? 0x191818 : 0xF8F6F4)).shadow(color: .black.opacity(0.3), radius: 13, y: 10))
    }

    @ViewBuilder private var content: some View {
        switch request.kind {
        case .day:
            event("Lunch with Sam", "13:00").modifier(came(0)).padding(.bottom, 8)
            event("Call", "16:00").modifier(came(0))
        case .message:
            speech("Are you on your way?", 0xE6E2DF, 0x1F1C1B)
            VStack(alignment: .trailing, spacing: 4) {
                speech("I\u{2019}m ten minutes late", 0x2279E0, 0xFFFFFF)
                Text(shown("Delivered")).font(.system(size: 12)).foregroundStyle(Color(hex: 0x746C68))
            }
            .frame(maxWidth: .infinity, alignment: .trailing).padding(.top, 10).modifier(came(0))
        case .downloads:
            Text(shown("84 files")).padding(.top, 2)
            HStack(spacing: 10) { ForEach(0..<5, id: \.self) { _ in Folder().fill(Color(hex: 0xC8432F)).frame(width: 50, height: 39) } }.padding(.top, 10).modifier(came(0))
            Text(shown("Sorted into 5 folders")).bold().padding(.top, 11).modifier(came(0.12))
        case .films:
            HStack(spacing: 13) { poster(0x30406E, 0); poster(0xC8432F, 1); poster(0x2F6B5C, 2) }.modifier(came(0))
        case .code:
            VStack(alignment: .leading, spacing: 8) {
                Text(shown("1 test failed"))
                Text(shown("Changed date.js")).modifier(came(0))
                Text(shown("12 tests passed")).bold().foregroundStyle(Color(hex: 0x6CD08A)).modifier(came(0.12))
            }
            .font(.system(size: 12.5, design: .monospaced)).padding(.top, 4)
        case .photos:
            HStack(spacing: 6) { ForEach(0..<6, id: \.self) { index in RoundedRectangle(cornerRadius: 5).fill(Color(hex: [0x7DB4CF, 0xE9C48C, 0xE58F6C, 0xE9C48C, 0x7DB4CF, 0xE58F6C][index])).frame(height: 40) } }
            event("Beach", "24 photos").padding(.top, 12).modifier(came(0))
        }
    }

    private func event(_ title: Phrase, _ detail: Phrase) -> some View {
        HStack { Text(title.text).fontWeight(.semibold); Spacer(); Text(detail.text) }
            .foregroundStyle(Color(hex: 0x6D2C14)).padding(.horizontal, 11).frame(height: 36).background(Color(hex: 0xFAE3D9), in: RoundedRectangle(cornerRadius: 7))
    }

    private func speech(_ text: Phrase, _ color: UInt32, _ ink: UInt32) -> some View {
        Text(text.text).foregroundStyle(Color(hex: ink)).padding(.horizontal, 13).frame(height: 36).background(Color(hex: color), in: RoundedRectangle(cornerRadius: 15))
    }

    private func poster(_ color: UInt32, _ index: Int) -> some View {
        Canvas { context, _ in
            context.scaleBy(x: 75.0 / 46, y: 108.0 / 66)
            switch index {
            case 0: context.fill(Path(ellipseIn: CGRect(x: 12, y: 13, width: 22, height: 22)), with: .color(Color(hex: 0xFFD27A)))
            case 1: context.fill(Path { $0.addLines([CGPoint(x: 8, y: 52), CGPoint(x: 23, y: 18), CGPoint(x: 38, y: 52)]); $0.closeSubpath() }, with: .color(Color(hex: 0xFFF3EA)))
            default: context.stroke(Path { $0.move(to: CGPoint(x: 8, y: 38)); $0.addQuadCurve(to: CGPoint(x: 38, y: 38), control: CGPoint(x: 23, y: 16)) }, with: .color(Color(hex: 0xFFCAA8)), style: StrokeStyle(lineWidth: 6, lineCap: .round))
            }
        }
        .frame(width: 75, height: 108).background(Color(hex: color), in: RoundedRectangle(cornerRadius: 8))
    }

    /// It comes up a little when it is there, one thing after the other.
    private func came(_ wait: Double) -> Came { Came(part: UnitCurve.easeInOut.value(at: min(1, max(0, (since - wait) / 0.4)))) }
    private struct Came: ViewModifier {
        let part: Double
        func body(content: Content) -> some View { content.opacity(part).offset(y: 8 * (1 - part)) }
    }
}

private struct Folder: Shape {
    func path(in area: CGRect) -> Path {
        let corner = area.height * 0.14
        return Path(roundedRect: CGRect(x: area.minX, y: area.minY + area.height * 0.14, width: area.width, height: area.height * 0.86), cornerRadius: corner)
            .union(Path(roundedRect: CGRect(x: area.minX, y: area.minY, width: area.width * 0.44, height: area.height * 0.5), cornerRadius: corner))
    }
}
