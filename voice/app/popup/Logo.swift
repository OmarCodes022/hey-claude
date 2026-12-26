import SwiftUI

/// The logo of the app: an armchair with a voice in its back. You sit, you talk, and the work gets done. It breathes, and the voice moves.
/// It is drawn, so it is sharp at any size, and `pictures.sh` makes the icon of the app from it. The pop-up and the menu bar have the burst.
/// With time 0 it stands still, for people who do not want motion.
struct Logo: View {
    let time: Double
    var size: CGFloat = 40

    var body: some View {
        Canvas { context, _ in Self.draw(&context, in: CGRect(x: 0, y: 0, width: size, height: size), time: time) }
            .frame(width: size, height: size).accessibilityHidden(true)
    }

    private static let bars: [(x: CGFloat, height: CGFloat, seconds: Double, ahead: Double)] =
        [(36, 12, 1.1, 0), (43, 22, 0.83, 0.4), (50, 30, 0.97, 0.7), (57, 18, 0.74, 0.2), (64, 11, 1.2, 0.9)]
    private static let light = Color(hex: 0xF58A5B), dark = Color(hex: 0xC8432F), arm = Color(hex: 0xE2603D), seat = Color(hex: 0xFFA877), foot = Color(hex: 0x8D3A29)

    /// On a field of 100 by 100.
    static func draw(_ context: inout GraphicsContext, in area: CGRect, time: Double) {
        var chair = context
        chair.translateBy(x: area.minX, y: area.minY)
        chair.scaleBy(x: area.width / 100, y: area.height / 100)
        for x in [27.0, 73] { chair.stroke(Path { $0.move(to: CGPoint(x: x, y: 86)); $0.addLine(to: CGPoint(x: x, y: 94)) }, with: .color(foot), style: StrokeStyle(lineWidth: 7, lineCap: .round)) }
        let sunk = time == 0 ? 0 : swing(time, every: 1.5)  // somebody breathes in it
        chair.translateBy(x: 50, y: 90)
        chair.scaleBy(x: 1 + 0.025 * sunk, y: 1 - 0.035 * sunk)
        chair.translateBy(x: -50, y: -90)
        func block(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ corner: CGFloat, _ color: GraphicsContext.Shading) {
            chair.fill(Path(roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerRadius: corner, style: .circular), with: color)
        }
        block(21, 8, 58, 66, 21, .linearGradient(Gradient(colors: [light, dark]), startPoint: CGPoint(x: 0, y: 8), endPoint: CGPoint(x: 0, y: 74)))
        for bar in bars {
            let height = bar.height * (time == 0 ? 1 : 0.5 + 0.58 * swing(time + bar.ahead, every: bar.seconds))
            block(bar.x - 2.2, 35 - height / 2, 4.4, height, 2.2, .color(Color(hex: 0xFFF3EA)))
        }
        block(24, 58, 52, 22, 9, .color(seat))
        block(7, 46, 21, 43, 10.5, .color(arm))
        block(72, 46, 21, 43, 10.5, .color(arm))
        block(18, 76, 64, 13, 6, .color(dark))
    }

    /// There and back between 0 and 1, softly. every: seconds for one way.
    static func swing(_ time: Double, every seconds: Double) -> Double { 0.5 - 0.5 * cos(.pi * time / seconds) }
}

extension Color {
    init(hex: UInt32) { self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255) }
}
