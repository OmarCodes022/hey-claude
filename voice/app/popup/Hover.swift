import CoreGraphics

/// Whether the mouse is on the pop-up. It grows and shrinks under the mouse, so the way out is wider than the way in: you have
/// left only when you are outside of everything it covered since you came. Else it flickers at the border.
struct Hover {
    private static let margin = 14.0
    private var reach: CGRect?
    var isOn: Bool { reach != nil }

    mutating func update(_ mouse: CGPoint, on frame: CGRect) {
        let wide = (reach ?? frame).union(frame)
        reach = (reach == nil ? frame : wide.insetBy(dx: -Self.margin, dy: -Self.margin)).contains(mouse) ? wide : nil
    }

    mutating func leave() { reach = nil }
}
