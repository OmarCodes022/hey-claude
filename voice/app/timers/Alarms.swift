import Foundation

/// All that are set, in a small file next to the settings. The app keeps them, because the voice of the call only has timers that end with it.
final class Alarms {
    static var now = { Date.now }  // another clock in tests
    private let file: URL
    private(set) var all: [Alarm] = []
    /// Rang, but nobody could say it yet. Until then they stay in the file.
    var rung: [Alarm] = []
    private(set) var ended: [Alarm] = []  // the last time
    private(set) var news: Phrase?  // for whoever can tell it
    private var isUnsaved = false

    /// From a damaged file it keeps every one that can still be read, and puts the file aside.
    init(file: URL = Settings.folder.appendingPathComponent("timers.json")) {
        self.file = file
        guard let data = try? Data(contentsOf: file) else { return }
        func read(_ data: Data) -> [Alarm]? { try? JSONDecoder().decode([Alarm].self, from: data) }
        if let good = read(data) { all = good.sorted { $0.at < $1.at }; return }
        let aside = file.deletingPathExtension().path + "-broken.json"
        try? FileManager.default.removeItem(atPath: aside)
        try? FileManager.default.copyItem(atPath: file.path, toPath: aside)
        all = String(decoding: data, as: UTF8.self).matches(of: #/\{[^{}]*\}/#).flatMap { read(Data("[\($0.0)]".utf8)) ?? [] }.sorted { $0.at < $1.at }
        (news, isUnsaved) = ("The file with your timers was damaged. Still set: \(Self.words(all))", true)
        keep()
    }

    var due: [Alarm] { all.filter { $0.at <= Self.now() && !rung.contains($0) } }
    var isSoon: Bool { all.first.map { $0.at.timeIntervalSince(Self.now()) < 1_800 } ?? false }
    /// For Claude, in English.
    var list: String { Self.list(all) }
    static func list(_ some: [Alarm]) -> String { words(some).english }
    static func words(_ some: [Alarm]) -> Phrase { some.isEmpty ? "none" : some.map { "\($0.label), \(Alarm.text($0.at, now: now())), in \(Pause.left($0.at, at: now()))" }.joined(by: "; ") }

    /// since: when you spoke of one that both the call and the app may hand on. Then the second is not set again.
    /// Gives back what is wrong, or nothing. What could not be written down is not set, or it would be lost later without a word.
    func set(_ text: String, since: Date? = nil) -> String? {
        guard let new = Alarm(text, now: Self.now()) else { return "in the future, exactly like '5m pasta', '1h30m', '7 hours', '18:00 call mum' (a time of the day, never 18h or 6 pm) or, for another day, '2027-01-31 09:00 dentist'. It rings once, never every day" }
        guard all.count < 100 else { return "one of at most 100" }
        if let since, all.contains(where: { $0.made >= since && $0.isSame(as: new) }) { return nil }
        let more = (all.filter { $0.at != new.at || $0.name != new.name } + [new]).sorted { $0.at < $1.at }
        guard save(more) else { return "saved, and that failed. Tell them that it is not set" }
        all = more
        return nil
    }

    /// By its name, its length, its time or words of it. When several fit, none ends: nobody would notice. Only those that nobody can tell apart end together.
    func end(_ words: String) -> String? {
        let fits = all.map { ($0, $0.fit(words, now: Self.now())) }, best = fits.compactMap { $0.1 }.min()
        let gone = words.lowercased() == "all" || words.isEmpty && all.count == 1 ? all : fits.filter { $0.1 != nil && $0.1 == best }.map { $0.0 }
        guard !gone.isEmpty else { return "off and one that is set, or off all. Set: \(list)" }
        guard gone.allSatisfy { $0.title == gone[0].title && $0.at.timeIntervalSince(gone[0].at) < 60 } || words.lowercased() == "all" else { return "off and only one of these, by its time like 'off \(gone[0].stamp)', or off all: \(Self.list(gone))" }
        ended = gone
        remove(gone)
        return nil
    }

    func remove(_ gone: [Alarm]) {
        rung.removeAll { gone.contains($0) }
        all.removeAll { gone.contains($0) }  // in any case, or it would ring for ever
        isUnsaved = true
        keep()
    }

    private var offset: Double?
    /// Call this often. When somebody sets the clock, or the Mac does, a timer must not ring an hour late.
    func followClock(_ now: Double = Date.now.timeIntervalSince1970, since start: Double = Double(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) / 1e9) {
        let new = now - start; defer { offset = new }
        guard let offset, abs(new - offset) > 2 else { return }
        all = all.map { rung.contains($0) ? $0 : $0.moved(by: new - offset) }.sorted { $0.at < $1.at }
        isUnsaved = true
    }

    /// Call this often: what could not be written, on a full disk, would ring once more after a restart.
    func keep() { if isUnsaved { isUnsaved = !save(all) } }

    private func save(_ new: [Alarm]) -> Bool { (try? JSONEncoder().encode(new).write(to: file, options: .atomic)) != nil }
}
