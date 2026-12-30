import Foundation

/// When a job in the middle steps aside: as soon as Claude judges that it is a long one, or when you begin with something else. It goes on as it is, only
/// its bubble moves to the edge. He is asked right after the start, when your words may tell it already, and again later, when his screen shows more.
extension Controller {
    static let front = "front", looks = [2.0, 30, 75, 150]  // seconds into the job

    var frontSince: Date { .now - (now - jobAt) }

    func stepAside() {
        guard job.isOpen, aside == nil, held == nil, !request.isEmpty else { return }
        log("steps aside")
        aside = (titles[requests] ?? Behind.title(request), frontSince, requests)
    }

    func checkOutlook() {
        let isWaiting = askedAt != nil || !permissions.waiting.isEmpty || session.state.needsClick  // for you, and not for him
        guard job.isOpen, aside == nil, held == nil, !isWaiting, session.state.isWorking, !request.isEmpty else { return }
        let age = now - jobAt, mine = requests
        if age >= Behind.long { return stepAside() }
        if looks.request != mine { looks = (mine, 0) }
        guard looks.count < Self.looks.count, age >= Self.looks[looks.count] else { return }
        looks.count += 1
        judge(looks.count == 1 ? [] : session.lines, after: age)
    }

    /// One small question gives both: whether it is long, and what to call it.
    func judge(_ screen: [String] = [], after age: Double = 0) {
        let mine = requests, question = Outlook.question(request, before: before, step: stepName, screen, after: age), claude = settings.claude
        guard !request.isEmpty else { return }
        titles[mine] = titles[mine] ?? (stepName.isEmpty ? Behind.title(request) : stepName)
        Task { [weak self] in
            guard let answer = await Outlook.ask(claude, question), let self else { return }
            log("is it long, after \(Int(age)) s: \(answer.isLong), called \(answer.title)")
            if !answer.title.isEmpty {
                titles[mine] = answer.title
                behind.name(mine, answer.title)
                if aside?.request == mine { aside?.title = answer.title }
            }
            titles = titles.filter { $0.key > self.requests - 20 }
            let isBehind = behind.jobs.contains { $0.since > self.frontSince - 1 }  // he has put it there himself, and it has its bubble
            if answer.isLong, requests == mine, session.state.isWorking, !isBehind, askedAt == nil { stepAside() }
        }
    }
}
