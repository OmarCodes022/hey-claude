import CoreGraphics

/// A place on the border of a screen: which side, and how far along it, from 0 to 1. So it stays sensible when the screen gets
/// another size. As everywhere on the Mac, y grows to the top.
struct Edge: Equatable {
    enum Side: String { case bottom, top, left, right }
    var side = Side.bottom, along = 1.0
    var screen = ""  // which one, or the main one while that is not there

    static let size = 36.0, gap = 12.0  // of the sign, and to the border
    private static let pull = 40.0  // how far a corner reaches

    init() {}

    /// The nearest place to where it was let go.
    init(nearest point: CGPoint, in area: CGRect, on screen: String) {
        let track = Self.track(area), x = min(max(point.x, track.minX), track.maxX), y = min(max(point.y, track.minY), track.maxY)
        let ways: [(Side, Double)] = [(.bottom, y - track.minY), (.top, track.maxY - y), (.left, x - track.minX), (.right, track.maxX - x)]
        side = ways.min { $0.1 < $1.1 }!.0
        let isFlat = side == .bottom || side == .top, length = isFlat ? track.width : track.height
        let far = isFlat ? x - track.minX : y - track.minY
        along = length <= 0 || far < Self.pull ? 0 : length - far < Self.pull ? 1 : far / length
        if !isFlat, along == 0 || along == 1 { (side, along) = (along == 0 ? .bottom : .top, side == .left ? 0 : 1) }  // a corner has one name
        self.screen = screen
    }

    /// Where the middle of the sign can be.
    private static func track(_ area: CGRect) -> CGRect {
        let inset = gap + size / 2
        return CGRect(x: area.minX + inset, y: area.minY + inset, width: max(0, area.width - 2 * inset), height: max(0, area.height - 2 * inset))
    }

    /// In whole points, as windows are.
    func middle(in area: CGRect) -> CGPoint {
        let track = Self.track(area), x = (track.minX + along * track.width).rounded(), y = (track.minY + along * track.height).rounded()
        switch side {
        case .bottom: return CGPoint(x: x, y: track.minY)
        case .top: return CGPoint(x: x, y: track.maxY)
        case .left: return CGPoint(x: track.minX, y: y)
        case .right: return CGPoint(x: track.maxX, y: y)
        }
    }

    /// The same, but next to the big bubble when that is in the way. It makes room for the widest one at once, or it would move with every word.
    func middle(in area: CGRect, beside bubble: CGRect?) -> CGPoint {
        let point = middle(in: area), reach = Self.size / 2 + Self.gap
        guard let bubble, !bubble.isEmpty else { return point }
        let room = bubble.insetBy(dx: min(0, (bubble.width - 600) / 2) - reach, dy: -reach).integral
        guard room.contains(point) else { return point }
        let track = Self.track(area)
        let ways = side == .bottom || side == .top
            ? [CGPoint(x: room.maxX, y: point.y), CGPoint(x: room.minX, y: point.y)] : [CGPoint(x: point.x, y: room.maxY), CGPoint(x: point.x, y: room.minY)]
        return ways.filter { $0.x >= track.minX && $0.x <= track.maxX && $0.y >= track.minY && $0.y <= track.maxY }
            .min { hypot($0.x - point.x, $0.y - point.y) < hypot($1.x - point.x, $1.y - point.y) } ?? point
    }

    static let step = 46.0  // from one sign to the next

    /// The next ones stand above it, or below when it is in the upper half, so that they never leave the screen.
    func middle(in area: CGRect, beside bubble: CGRect?, index: Int) -> CGPoint {
        var point = middle(in: area, beside: bubble)
        point.y += (point.y > area.midY ? -1 : 1) * Self.step * Double(index)
        return point
    }

    /// The screen with this point, or the one next to it.
    static func screen(at point: CGPoint, among frames: [CGRect]) -> Int? {
        func away(_ frame: CGRect) -> Double { hypot(max(frame.minX - point.x, 0, point.x - frame.maxX), max(frame.minY - point.y, 0, point.y - frame.maxY)) }
        return frames.firstIndex { $0.contains(point) } ?? frames.indices.min { away(frames[$0]) < away(frames[$1]) }
    }

    // One short text, for the settings: "bottom 1.0 37D8832A-2D66-02CA-B9F7-8F30A301B230"

    var text: String { "\(side.rawValue) \((along * 10_000).rounded() / 10_000) \(screen)" }

    init?(_ text: String) {
        let parts = text.split(separator: " ", maxSplits: 2).map(String.init)
        guard parts.count >= 2, let side = Side(rawValue: parts[0]), let along = Double(parts[1]), (0...1).contains(along) else { return nil }
        (self.side, self.along, screen) = (side, along, parts.count > 2 ? parts[2] : "")
    }
}

/// Where the sign, its list and the buttons are. The burst stays where it is, and the list grows from it into the screen. So no
/// button comes under a mouse that is on the sign: a second click cannot stop anything.
struct SignLayout: Equatable {
    static let row = 48.0, width = 310.0, button = CGSize(width: 58, height: 26)
    var frame: CGRect
    var isLeft: Bool, isUp: Bool  // the ways it grows

    static func small(at middle: CGPoint, in area: CGRect) -> SignLayout {
        let half = Edge.size / 2
        return SignLayout(frame: CGRect(x: middle.x - half, y: middle.y - half, width: Edge.size, height: Edge.size), isLeft: middle.x > area.midX, isUp: middle.y < area.midY)
    }

    static func list(at middle: CGPoint, count: Int, in area: CGRect, beside bubble: CGRect?) -> SignLayout {
        let isLeft = middle.x > area.midX, isUp = middle.y < area.midY, half = row / 2, height = row * Double(count)
        func grown(_ isLeft: Bool) -> SignLayout {
            SignLayout(frame: CGRect(x: isLeft ? middle.x + half - width : middle.x - half, y: isUp ? middle.y - half : middle.y + half - height, width: width, height: height), isLeft: isLeft, isUp: isUp)
        }
        let bubble = bubble ?? .null
        if let free = [grown(isLeft), grown(!isLeft)].first(where: { area.contains($0.frame) && !$0.frame.intersects(bubble) }) { return free }
        var list = grown(isLeft)
        if list.frame.intersects(bubble) { list.frame.origin.y = isUp ? bubble.maxY + Edge.gap : bubble.minY - Edge.gap - height }
        list.frame.origin.x = max(area.minX, min(list.frame.minX, area.maxX - width))
        list.frame.origin.y = max(area.minY, min(list.frame.minY, area.maxY - height))
        return list
    }

    /// The first job is next to the burst it grew from, so a new one moves none of the others.
    func button(_ index: Int) -> CGRect {
        let bottom = isUp ? frame.minY + Self.row * Double(index) : frame.maxY - Self.row * Double(index + 1)
        return CGRect(x: isLeft ? frame.minX + 10 : frame.maxX - 10 - Self.button.width, y: bottom + (Self.row - Self.button.height) / 2, width: Self.button.width, height: Self.button.height)
    }
}

/// From one place to another: fast at first, then slower.
struct Glide {
    let from: CGRect, to: CGRect, start: Double, seconds: Double

    func isOver(at time: Double) -> Bool { time - start >= seconds }

    func frame(at time: Double) -> CGRect {
        let left = pow(1 - min(1, max(0, (time - start) / seconds)), 3)
        func between(_ a: Double, _ b: Double) -> Double { b + (a - b) * left }
        return CGRect(x: between(from.minX, to.minX), y: between(from.minY, to.minY), width: between(from.width, to.width), height: between(from.height, to.height))
    }
}
