import CoreGraphics
import Foundation

/// The small sign for jobs behind: where it is, where its list opens, and what the list shows.
@MainActor func signs() {
    let wide = CGRect(x: 0, y: 80, width: 2560, height: 1330), small = CGRect(x: 2560, y: 0, width: 1024, height: 615), tall = CGRect(x: -900, y: 0, width: 900, height: 1500)
    let areas = [wide, small, tall]
    func at(_ x: Double, _ y: Double, _ area: CGRect = CGRect(x: 0, y: 80, width: 2560, height: 1330)) -> Edge { Edge(nearest: CGPoint(x: x, y: y), in: area, on: "A") }

    // The place

    check("bottom right from the start", Edge().middle(in: wide) == CGPoint(x: 2530, y: 110))
    check("the nearest side", at(1000, 300).side == .bottom && at(1000, 1200).side == .top && at(200, 700).side == .left && at(2400, 700).side == .right)
    check("it stays where it was along the side", at(1000, 300).middle(in: wide) == CGPoint(x: 1000, y: 110) && at(200, 700).middle(in: wide).y == 700)
    check("a corner catches it a little", at(2510, 130).along == 1 && at(60, 100).along == 0 && at(2480, 100).along < 1)
    check("a corner has one name", at(20, 95) == at(27, 130) && at(2559, 1409).side == .top && at(2545, 1380) == at(2500, 1409))
    check("let go outside of the area", at(5000, -400) == at(2550, 90) && at(-300, 700).side == .left && at(1280, 9000).middle(in: wide) == CGPoint(x: 1280, y: 1380))
    check("on a screen of another size it is as far along", at(1280, 100).middle(in: small).x == small.midX && at(2550, 90).middle(in: small) == CGPoint(x: 3554, y: 30))
    check("an area without any room", Edge(nearest: .zero, in: .zero, on: "").along == 0)
    for area in areas {
        for x in stride(from: area.minX - 100, through: area.maxX + 100, by: 61) { for y in stride(from: area.minY - 100, through: area.maxY + 100, by: 53) {
            let edge = Edge(nearest: CGPoint(x: x, y: y), in: area, on: "A"), middle = edge.middle(in: area)
            let ways = [middle.x - area.minX, area.maxX - middle.x, middle.y - area.minY, area.maxY - middle.y]
            check("always on the border, and all of it to be seen", abs(ways.min()! - 30) < 0.001)
            check("let go again, it stays", Edge(nearest: middle, in: area, on: "A").middle(in: area) == middle)
            for count in 1...4 {
                let sign = SignLayout.small(at: middle, in: area), list = SignLayout.list(at: middle, count: count, in: area, beside: nil)
                check("sign and list are in the area", area.contains(sign.frame) && area.contains(list.frame))
                check("no button comes under the sign", (0..<count).allSatisfy { !list.button($0).insetBy(dx: -4, dy: -4).intersects(sign.frame) && list.frame.contains(list.button($0)) })
                check("a new job moves none of the others", (0..<count).allSatisfy { list.button($0) == SignLayout.list(at: middle, count: 4, in: area, beside: nil).button($0) })
            }
        } }
    }

    check("whole points, or the window is never quite where it should be", (0...100).allSatisfy { var edge = Edge(); edge.along = Double($0) / 100; let middle = edge.middle(in: tall); return middle.x == middle.x.rounded() })

    // Saved as text

    let saved = at(1234, 90)
    check("saved and restored", Edge(saved.text)?.screen == "A" && abs(Edge(saved.text)!.along - saved.along) < 0.0001 && Edge(Edge().text) == Edge())
    check("nonsense is not a place", ["", "bottom", "middle 0.5 A", "left 2 A", "left nan A", "left -0.1 A", "left x A"].allSatisfy { Edge($0) == nil })
    check("a name with spaces", Edge("left 0.5 Studio Display (2)")?.screen == "Studio Display (2)" && Edge("top 0")?.screen == "")

    // The big bubble

    for (y, edge) in [(104.0, at(1280, 100)), (1326.0, at(1280, 1400))] {
        let pill = CGRect(x: 1080, y: y, width: 400, height: 60), beside = edge.middle(in: wide, beside: pill)
        check("it steps aside", abs(beside.x - 1280) > 300 + 14 && beside.y == edge.middle(in: wide).y)
        check("and stays there while the bubble grows", (100...600).allSatisfy { edge.middle(in: wide, beside: CGRect(x: 1280 - Double($0) / 2, y: y, width: Double($0), height: 60)) == beside })
        check("and comes back", edge.middle(in: wide, beside: nil) == edge.middle(in: wide))
        check("to the nearer side", at(1100, 100).middle(in: wide, beside: pill).x < 980 || y > 1000)
    }
    let pill = CGRect(x: 1080, y: 104, width: 400, height: 60)
    check("elsewhere it stays", [at(2550, 90), at(300, 100), at(1280, 1400), at(20, 700)].allSatisfy { $0.middle(in: wide, beside: pill) == $0.middle(in: wide) })
    for area in areas { for part in stride(from: 0.0, through: 1, by: 0.02) {
        var edge = Edge(); edge.along = part
        let pill = CGRect(x: area.midX - 300, y: area.minY + 24, width: 600, height: 60), middle = edge.middle(in: area, beside: pill)
        let list = SignLayout.list(at: middle, count: 3, in: area, beside: pill)
        check("never over the bubble, on any screen", !SignLayout.small(at: middle, in: area).frame.intersects(pill) && !list.frame.intersects(pill) && area.contains(list.frame))
    } }

    // Screens

    let frames = [CGRect(x: 0, y: 0, width: 2560, height: 1440), CGRect(x: 2560, y: 0, width: 1024, height: 640)]
    check("the screen it is on", Edge.screen(at: CGPoint(x: 3000, y: 300), among: frames) == 1 && Edge.screen(at: CGPoint(x: 2559, y: 300), among: frames) == 0)
    check("outside of all, the nearest", Edge.screen(at: CGPoint(x: 3000, y: 900), among: frames) == 1 && Edge.screen(at: CGPoint(x: -50, y: 2000), among: frames) == 0 && Edge.screen(at: .zero, among: []) == nil)

    // Gliding

    let glide = Glide(from: CGRect(x: 0, y: 0, width: 28, height: 28), to: CGRect(x: 100, y: 50, width: 300, height: 88), start: 10, seconds: 0.3)
    check("from here to there", glide.frame(at: 10) == glide.from && glide.frame(at: 10.3) == glide.to && glide.frame(at: 99) == glide.to && !glide.isOver(at: 10.2) && glide.isOver(at: 10.3))
    check("fast at first", glide.frame(at: 10.1).minX > 60)

    // The list

    func job(_ id: String, _ detail: String = "") -> Sign.Job { Sign.Job(id: id, title: "Job \(id)", since: Date(timeIntervalSince1970: 0), detail: detail) }
    let three = Sign.rows([], [job("a"), job("b"), job("c")], isOpen: false)
    check("one line for each", three.map(\.job.id) == ["a", "b", "c"] && three.allSatisfy { $0.state == .runs })
    let open = Sign.rows(three, [job("b", "day 2"), job("d")], isOpen: true)
    check("what ended keeps its place while you look, and new ones come last", open.map(\.job.id) == ["a", "b", "c", "d"] && open.map(\.state) == [.ended, .runs, .ended, .runs] && open[1].job.detail == "day 2")
    check("closed, only what runs", Sign.rows(open, [job("d")], isOpen: false).map(\.job.id) == ["d"])
    var stopping = three; stopping[1].state = .stopping
    check("stopping stays so until it has ended", Sign.rows(stopping, [job("a"), job("b", "x"), job("c")], isOpen: true)[1].state == .stopping)
    let stopped = Sign.rows(stopping, [job("a"), job("c")], isOpen: true)
    check("then it says so, and goes on saying it", stopped[1].state == .stopped && Sign.rows(stopped, [job("a")], isOpen: true).map(\.state) == [.runs, .stopped, .ended])
    func age(_ seconds: Double) -> String { Sign.age(Date(timeIntervalSince1970: 0), at: Date(timeIntervalSince1970: seconds)) }
    check("since when", [-99, 59, 60, 3599, 3600, 3661, 90_000].map(age) == ["Just started", "Just started", "1 min", "59 min", "1 h", "1 h 1 min", "25 h"])

    // One above the other

    for area in areas { for edge in [Edge(), at(20, 700), at(1000, 1400), at(2550, 1000)] {
        let all = (0..<4).map { edge.middle(in: area, beside: nil, index: $0) }
        check("a stack that stays on the screen", zip(all, all.dropFirst()).allSatisfy { abs($0.y - $1.y) == Edge.step && $0.x == $1.x } && all.allSatisfy { area.insetBy(dx: 18, dy: 18).contains($0) })
        check("no two under the same mouse", (1..<4).allSatisfy { !SignLayout.list(at: all[0], count: 1, in: area, beside: nil).frame.intersects(SignLayout.small(at: all[$0], in: area).frame) })
    } }

    // The flight

    let away = Route(from: CGRect(x: 1100, y: 104, width: 360, height: 60), to: CGRect(x: 2520, y: 92, width: 28, height: 28)), home = Route(from: away.to, to: CGRect(x: 1252, y: 104, width: 56, height: 56), isLanding: false)
    check("it leaves from the bubble and lands on its place", away.frame(at: 0) == away.from && abs(away.frame(at: away.seconds).midX - 2534) < 0.01 && abs(away.frame(at: away.seconds).width - 28) < 0.01)
    check("in an arc", { let high = stride(from: 0.0, through: 0.6, by: 0.01).map { away.frame(at: $0).midY }.max()!; return high > 170 && high < 210 }())
    check("closed before it arrives", away.frame(at: 0.42).width < 29 && away.frame(at: 0.42).midX < 2530)
    check("never back, never a jump", stride(from: 0.0, through: 0.6, by: 0.01).allSatisfy { let a = away.frame(at: $0), b = away.frame(at: $0 + 0.01); return b.midX >= a.midX - 0.01 && b.midX - a.midX < 130 })
    check("a small bounce", stride(from: 0.6, through: 0.82, by: 0.01).map { away.frame(at: $0).width }.max()! > 30 && stride(from: 0.6, through: 0.82, by: 0.01).map { away.frame(at: $0).width }.max()! < 35)
    check("the words are gone early, and the way back ends open", away.words(at: 0) == 1 && away.words(at: 0.13) == 0 && home.opacity(at: 0.4) == 1 && home.opacity(at: 0.6) == 0 && home.frame(at: 0.6).width == 56)
}
