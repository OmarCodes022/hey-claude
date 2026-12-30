import Foundation

/// What he does while you go on: jobs that run at the same time, and their results until you have heard them.
/// Each job ends alone, and each one ends with a sentence, also when it went wrong. It knows nothing of the call, so it can be tested as it is.
struct Behind: Codable, Equatable {
    enum End: String, Codable { case done, failed, stopped, lost }
    /// steps: what still runs of it, by the ids of Claude Code. One request can have several.
    struct Job: Codable, Equatable { let id: String; var title: String; let since: Date; var steps: [String], request: Int? }
    struct Result: Codable, Equatable { let id: String, title: String, text: String, end: End, at: Date }

    /// A few of their own words, to tell it from the others.
    static func title(_ request: String) -> String {
        let words = request.split(whereSeparator: \.isWhitespace).drop { (Phrase.language == "fr" ? frenchStarts : starts).contains($0.lowercased().filter(\.isLetter)) }
        var title = ""
        for word in words { if title.count + word.count > 40 { break }; title += (title.isEmpty ? "" : " ") + word }
        title = title.trimmingCharacters(in: CharacterSet(charactersIn: " .,?!;:"))
        return title.isEmpty ? shown("Your request") : title.prefix(1).uppercased() + title.dropFirst()
    }

    private static let starts: Set = ["claude", "hey", "okay", "ok", "please", "can", "could", "you", "and", "also", "then"]
    private static let frenchStarts: Set = ["claude", "hey", "ok", "okay", "alors", "bon", "dis", "euh", "estce", "que", "tu", "peux", "pourrais", "peuxtu", "pourraistu", "vous", "pouvez", "pourriez", "pouvezvous", "pourriezvous", "me", "et", "aussi"]

    static let most = 3  // at the same time
    static let long = 240.0  // seconds after which it steps aside in any case. Usually Claude has judged before, see Outlook
    static let gathers = 1.5  // seconds a result waits for others, so that they make one sentence
    static let longest = 43_200.0  // a watch that never comes true

    private(set) var jobs: [Job] = [], results: [Result] = []
    private var over: [String] = []  // ids that have ended: the end can stand in the transcript twice
    var isFull: Bool { jobs.count >= Self.most }
    /// Those that began a short while ago. For the others the Mac may sleep.
    func young(at now: Date) -> [Job] { jobs.filter { now.timeIntervalSince($0.since) < Self.long } }

    /// request: the number of the one that it belongs to, when it has no title of its own.
    mutating func began(_ id: String, _ title: String, request: Int? = nil, at now: Date) {
        guard !over.contains(id), !jobs.contains(where: { $0.steps.contains(id) }) else { return }
        if let request, let same = jobs.firstIndex(where: { $0.request == request }) { return jobs[same].steps.append(id) }
        jobs.append(Job(id: id, title: title, since: now, steps: [id], request: request))
    }

    /// Claude has found a better name for it.
    mutating func name(_ request: Int, _ title: String) { if let at = jobs.firstIndex(where: { $0.request == request }) { jobs[at].title = title } }

    /// text: what he found out. Without one, the app has a plain sentence for it.
    mutating func ended(_ id: String, _ end: End, _ text: String = "", at now: Date) {
        guard let at = jobs.firstIndex(where: { $0.steps.contains(id) }) else { return }
        jobs[at].steps.removeAll { $0 == id }
        guard jobs[at].steps.isEmpty else { return over = (over + [id]).suffix(50) }
        let job = jobs.remove(at: at), text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        over = (over + [id]).suffix(50)
        guard end == .lost || end != .stopped && !text.isEmpty else { return }  // he tells the others himself
        results.append(Result(id: id, title: job.title, text: end == .lost || text.isEmpty ? Self.words(job.title, end) : text, end: end, at: now))
    }

    private static func words(_ title: String, _ end: End) -> String {
        switch end {
        case .done: shown("\u{201C}\(title)\u{201D} is done.")
        case .failed: shown("\u{201C}\(title)\u{201D} did not work.")
        case .stopped: shown("I stopped \u{201C}\(title)\u{201D}.")
        case .lost: shown("\u{201C}\(title)\u{201D} was cut off, and I did not finish it.")
        }
    }

    /// All that is due, oldest first, as one text. Once given, it is gone from here.
    mutating func due(at now: Date) -> String? {
        guard let first = results.first, now.timeIntervalSince(first.at) >= Self.gathers || jobs.isEmpty else { return nil }
        defer { results = [] }
        return results.map(\.text).joined(separator: " ")
    }

    // They end with the app. So their names stand in a file as long as they run, and after a crash he can say what was lost.
    nonisolated(unsafe) static var file = Settings.folder.appendingPathComponent("behind.json")  // another one in tests
    func keep() {
        if jobs.isEmpty { try? FileManager.default.removeItem(at: Self.file) } else { try? JSONEncoder().encode(jobs).write(to: Self.file, options: .atomic) }
    }
    /// What an app before this one left there. Only once, and nothing that is long forgotten.
    static func left(at now: Date) -> String? {
        defer { try? FileManager.default.removeItem(at: file) }
        guard let data = try? Data(contentsOf: file), let jobs = try? JSONDecoder().decode([Job].self, from: data) else { return nil }
        var old = Behind()
        for job in jobs where now.timeIntervalSince(job.since) < longest { old.began(job.id, job.title, at: job.since) }
        old.lostAll(at: now)
        return old.due(at: now)
    }

    /// The app or his session is gone, and with it all that ran. Each one gets its sentence.
    mutating func lostAll(at now: Date) { jobs.flatMap(\.steps).forEach { ended($0, .lost, at: now) } }
    func tooOld(at now: Date) -> [Job] { jobs.filter { now.timeIntervalSince($0.since) > Self.longest } }

    enum Choice: Equatable { case none, one(Job), which([Job]) }
    /// "Stop", or "stop the photos". Words that fit none of them are no reason to end something.
    func meant(by words: String = "") -> Choice {
        guard !jobs.isEmpty else { return .none }
        let said = Set(Self.parts(words))
        guard !said.isEmpty else { return jobs.count == 1 ? .one(jobs[0]) : .which(jobs) }
        let scores = jobs.map { job in Self.parts(job.title).filter { part in said.contains { $0 == part || min($0.count, part.count) > 3 && ($0.hasPrefix(part) || part.hasPrefix($0)) } }.count }
        guard let best = scores.max(), best > 0 else { return .none }
        let fits = zip(jobs, scores).filter { $0.1 == best }.map(\.0)
        return fits.count == 1 ? .one(fits[0]) : .which(fits)
    }
    private static let small: Set = ["the", "a", "an", "my", "your", "to", "for", "of", "and", "on", "in", "it", "is", "that", "this", "stop", "watching", "end"]
    private static func parts(_ text: String) -> [String] { text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { !small.contains($0) } }
}

extension Controller {
    /// The step he was at goes on beside, because something else came in, or because he gave it to a helper.
    func wentBehind(_ id: String, _ title: String?) {
        // He works on several, and nobody says which of them this step is for: then it is called by what it does.
        let isMixed = joined && waiting == nil && aside == nil, own = aside?.title ?? (isMixed && !popup.doing.isEmpty ? popup.doing : titles[requests] ?? (stepName.isEmpty ? Behind.title(request) : stepName))
        behind.began(id, title ?? own, request: title == nil && !isMixed ? aside?.request ?? requests : nil, at: aside?.since ?? (isMixed || !job.isOpen ? .now : frontSince))
        aside = nil
        if titles[requests] == nil { judge() }
        log("goes on behind: \(behind.jobs.count)")
    }

    func tellLost() {
        guard let words = Behind.left(at: .now) else { return }
        log("told what was lost: \(words)")
        tell(said: words)
        relay(words, note: Relay.say(words))
    }

    /// Nothing runs for ever. And what he was asked to end, and nobody has heard of since, is not there any more.
    func checkBehind() {
        let old = behind.tooOld(at: .now).filter { endedAt[$0.id] == nil }
        if !old.isEmpty { end(old) }
        // "Stop" also reaches the call, and that can cut off the turn in which he ends it. So he is asked once more.
        for (id, at) in endedAt where now - at > 8 && !askedTwice.contains(id) && !session.state.isWorking {
            guard let job = behind.jobs.first(where: { $0.id == id }) else { continue }
            log("ends it once more")
            askedTwice.insert(id)
            session.note(Relay.end(job.steps, "\u{201C}\(job.title)\u{201D}"))
        }
        for (id, at) in endedAt where now - at > 40 {
            endedAt[id] = nil
            behind.jobs.filter { $0.id == id }.flatMap(\.steps).forEach { behind.ended($0, .stopped, at: .now) }
        }
    }

    /// The button in the list of the small sign.
    func stopBehind(_ id: String) {
        if id == Self.front { return stopEverything() }
        guard let job = behind.jobs.first(where: { $0.id == id }) else { return }
        end([job])
    }

    func endedBehind(_ id: String, _ end: Behind.End) {
        if end == .stopped { stoppedIds.insert(id) }
        guard let job = behind.jobs.first(where: { $0.steps.contains(id) }) else { return }
        behind.ended(id, end == .lost ? .stopped : end, at: .now)
        if end == .done || end == .failed, !behind.jobs.contains(where: { $0.id == job.id }) { sign.finish(job.id) }  // its sign waits until you hear of it
        if end == .lost, endedAt[job.id] == nil, !behind.jobs.contains(where: { $0.id == job.id }) {
            // Nobody asked for it, for example because "stop" in front took it along. His own word that he ended it can come a moment later.
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(2))
                guard let self, now - stoppedAllAt > 10, now - tookBackAt > 15, stoppedIds.isDisjoint(with: job.steps + [id]) else { return }
                let words = shown("\u{201C}\(job.title)\u{201D} was stopped, and is not done.")
                relay(words, note: Relay.say(words))
            }
        }
        if end == .done || end == .failed { endedJobAt = now; if noteAtWork { endedInNote = true } }
        log("ended behind: \(end.rawValue)")
    }
}
