import CoreGraphics
import Foundation

/// All jobs at the edge, each with its own small sign, one above the other. One flies there from the middle when it steps aside, and comes back with its result.
@MainActor
final class Signs {
    var stop: (String) -> Void = { _ in }  // the id of the job
    var placed: (String) -> Void = { _ in }  // you have dragged one, so this is to be saved
    var place = Edge().text { didSet { if place != oldValue { all.forEach { $0.sign.place = place } } } }
    var avoid: CGRect? { didSet { if avoid != oldValue { all.forEach { $0.sign.avoid = avoid } } } }
    /// Where a bubble leaves from, and comes back to. Nothing means that it only fades.
    var bubble: () -> (frame: CGRect, words: String)? = { nil }
    var middle: () -> CGRect? = { nil }
    var isCalm: () -> Bool = { Sign.isCalm }

    private struct One { var job: Sign.Job; let sign: Sign; var isReady = false, readyAt = Date.distantPast }
    private var all: [One] = [], ready: Set<String> = [], flights: [String: Flight] = [:], visitor: String?
    private var home: String?  // the screen on which you talked last

    var jobs: [Sign.Job] = [] { didSet { if jobs != oldValue { update(oldValue) } } }
    /// Done, but not told yet: it has a bright ring.
    var waiting: [String] { all.filter(\.isReady).map(\.job.id) }
    var isFlying: Bool { !flights.isEmpty }
    var frames: [CGRect] { all.compactMap { $0.sign.panel?.frame } }

    /// This job is done, and its sign stays until you hear of it.
    func finish(_ id: String) { ready.insert(id) }

    private func update(_ old: [Sign.Job]) {
        // The one in front has gone on behind. It is the same job, and only has another id now.
        if let gone = all.firstIndex(where: { one in !one.isReady && !jobs.contains { $0.id == one.job.id } && !ready.contains(one.job.id) }), let new = jobs.first(where: { job in !all.contains { $0.job.id == job.id } && job.title == all[gone].job.title }) {
            if let flight = flights.removeValue(forKey: all[gone].job.id) { flights[new.id] = flight }
            all[gone].job = new
        }
        for (at, one) in all.enumerated().reversed() where !jobs.contains(where: { $0.id == one.job.id }) {
            if ready.remove(one.job.id) != nil { (all[at].isReady, all[at].readyAt, one.sign.isReady) = (true, .now, true) } else if !one.isReady { remove(at) }
        }
        for job in jobs {
            if let at = all.firstIndex(where: { $0.job.id == job.id }) { all[at].job = job; if flights[job.id] == nil, visitor != job.id { all[at].sign.jobs = [job] } } else { add(job) }
        }
        ready = ready.filter { id in jobs.contains { $0.id == id } }
        order()
    }

    private func order() { for (at, one) in all.enumerated() { one.sign.index = at } }

    private func add(_ job: Sign.Job) {
        let sign = Sign()
        sign.place = place
        (sign.index, sign.avoid) = (all.count, avoid)
        sign.stop = { [weak self] id in self?.stop(id) }
        sign.placed = { [weak self, weak sign] new in
            guard let self, let sign else { return }
            home = sign.home
            place = new
            all.forEach { $0.sign.home = sign.home }
            placed(new)
        }
        all.append(One(job: job, sign: sign))
        let from = bubble()
        if let from, let screen = sign.screenID(at: CGPoint(x: from.frame.midX, y: from.frame.midY)) { home = screen; all.forEach { $0.sign.home = screen } } else {
            home = middle().flatMap { sign.screenID(at: CGPoint(x: $0.midX, y: $0.midY)) } ?? home  // it was put away, and this is where it would be
            all.forEach { $0.sign.home = home }
        }
        fly(job.id, from: from)
    }

    private func fly(_ id: String, from: (frame: CGRect, words: String)?) {
        guard let one = all.first(where: { $0.job.id == id }) else { return }
        guard let from, !isCalm(), let to = one.sign.spot else { return one.sign.jobs = [one.job] }
        var now = id  // its id can change on the way
        flights[id] = Flight(Route(from: from.frame, to: to), words: from.words) { [weak self] in
            guard let self else { return }
            now = all.first { $0.sign === one.sign }?.job.id ?? id
            flights[now] = nil
            guard let landed = all.first(where: { $0.sign === one.sign }) else { return }
            landed.sign.fades = false
            landed.sign.jobs = [landed.job]
        }
    }

    /// One that nobody waits for any more fades where it is.
    private func remove(_ at: Int) {
        let one = all.remove(at: at)
        flights.removeValue(forKey: one.job.id)?.end()
        one.sign.isReady = false
        one.sign.jobs = []
    }

    /// He tells the result now, so it comes back to the middle. Gives back whether something flies.
    @discardableResult func deliver() -> Bool {
        let come = all.filter(\.isReady)
        all.removeAll { $0.isReady }
        order()
        return come.map(back).contains(true)
    }

    /// There is nothing to tell after all.
    func forget() { for at in all.indices.reversed() where all[at].isReady { remove(at) }; order() }

    private func back(_ one: One) -> Bool {
        guard !isCalm(), let from = one.sign.panel?.frame, let to = middle() else { one.sign.isReady = false; one.sign.jobs = []; return false }
        one.sign.vanish()
        let id = "back \(one.job.id)"
        flights[id] = Flight(Route(from: from, to: to, isLanding: false)) { [weak self] in self?.flights[id] = nil }
        return true
    }

    /// The only job has a question for you. It comes to the middle for that, and goes back afterwards.
    func visit(_ isAsking: Bool) {
        if isAsking {
            guard !isCalm(), visitor == nil, all.count == 1, let one = all.first, flights.isEmpty, back(one) else { return }
            visitor = one.job.id
        } else if let id = visitor {
            visitor = nil
            fly(id, from: bubble())
        }
    }

    /// Told in another way, or never. It does not wait for ever.
    func tidy() { for (at, one) in all.enumerated().reversed() where one.isReady && -one.readyAt.timeIntervalSinceNow > 60 { remove(at); order() } }
}
