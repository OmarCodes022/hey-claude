import AppKit

/// What the pop-up shows.
extension Controller {
    func draw(_ state: Session.State) {
        drawSigns(state)
        if now < landsAt, popup.state == .hidden { return }  // it opens where the small one lands
        let hasWork = job.isOpen && aside?.request != requests && held == nil
        if popup.hasWork != hasWork { popup.hasWork = hasWork }  // only what changed, or the pop-up is drawn again each time
        let isVoice = microphone.isTalking && -spokeAt.timeIntervalSinceNow > 0.8
        holdBack(isVoice)
        if isVoice != popup.isVoice, flow.isOpen { log(isVoice ? "you talk" : "pause") }
        if popup.isVoice != isVoice { popup.isVoice = isVoice }
        if popup.isHeld != flow.isByHand { popup.isHeld = flow.isByHand }
        if flow.isByHand, popup.isFollowing { popup.isFollowing = false }
        let isTaken = !flow.isOpen && state.talk == .speaking
        if popup.isTaken != isTaken { popup.isTaken = isTaken }
        let timeLeft = isVoice ? 1 : flow.timeLeft(at: now)
        if popup.timeLeft != timeLeft { popup.timeLeft = timeLeft }
        if askedAt != nil { popup.show(.asking, popupQuestion) }
        else if stoppingSince != nil { popup.show(.stopping) }
        else if now < stoppedUntil { popup.show(.stopped) }
        else if let note, note != systemNote || !(flow.isOpen || state.talk == .speaking && !flow.isSilent) { popup.show(.note, shownNote ?? note) }  // a window of macOS can stay for long, and you go on talking
        else if state.talk == .speaking, !flow.isSilent { drawTalking() }
        else if flow.isOpen, talk == .connecting || talk == .off { drawLoading() }
        else if flow.isOpen, !flow.isHeld, state.talk == .thinking, now - (thinksSince ?? now) > 1 { popup.show(.thinking) }
        else if flow.isOpen {
            if isVoice, microphone.isSaying { (popup.isFollowing, popup.hasSpoken) = (false, true) }  // now you do, so it is like after its name
            popup.show(popup.isFollowing ? .following : .listening, popup.isFollowing ? spoken : "")
        }
        else if let sent, sent.hasVoice || state.talk == .thinking { popup.show(.thinking) }
        else if hasWork, !hidesWork, !state.needsClick { popup.show(.working) }
        else if awaitsSince != nil, !state.needsClick { popup.show(.thinking) }
        else { popup.show(.hidden) }
        thinksSince = state.talk == .thinking ? thinksSince ?? now : nil
        for key in [HotKeys.Key.yes, .no] { keys.set(key, on: askedAt != nil) }
        keys.set(.dismiss, on: isYourTurn || awaitsSince != nil || state.talk == .speaking && !flow.isSilent)
        let isActive = isYourTurn || awaitsSince != nil || state.isWorking && aside == nil || state.talk == .speaking || !permissions.waiting.isEmpty
        keys.set(.stop, on: isActive && !(keys.shortcuts[.stop]?.belongsToTerminals == true && isTerminalInFront))
    }

    /// Each job at the edge has its own small bubble.
    private func drawSigns(_ state: Session.State) {
        let isTold = !job.isOpen && aside != nil && state.talk == .speaking && !flow.isSilent && (untold.isEmpty || startedTalking > reportedAt)
        if isTold { sign.finish(Self.front) }
        if isTold || !job.isOpen && untold.isEmpty { aside = nil }  // told, or there is nothing to tell
        let all = behind.jobs.map { Sign.Job(id: $0.id, title: $0.title, since: $0.since) } + (aside.map { [Sign.Job(id: Self.front, title: $0.title, since: $0.since)] } ?? [])
        if !all.isEmpty { sign.avoid = popup.place }  // first, so that none ever appears under the bubble
        if sign.jobs != all {
            let leaves = aside != nil && !sign.jobs.contains { $0.id == Self.front }
            sign.jobs = all
            if leaves, popup.state == .working { popup.vanish() }  // it is on its way to the edge
        }
        if isTold { comesBack() }
        sign.visit(askedAt != nil && all.count == 1 && !(job.isOpen && aside == nil))
        sign.tidy()
    }

    /// You hear the result now, so its small bubble comes to the middle and opens there.
    func comesBack() { if sign.deliver() { landsAt = now + 0.45 } }

    /// From your name for him until your words have reached him. A "never mind" would come too late otherwise.
    private func holdBack(_ isVoice: Bool) {
        if flow.isOpen, isVoice { heardYouAt = now }
        let talks = flow.isOpen && now - calledAt < 3 || now - heardYouAt < 1.5
        guard talks != isHeldBack else { return }
        isHeldBack = talks
        if talks { FileManager.default.createFile(atPath: Hands.talking.path, contents: nil) } else { try? FileManager.default.removeItem(at: Hands.talking) }
    }

    /// Its first words do not get a screen when they only start a job: Working stays, or comes in their place.
    func drawTalking() {
        if job.isOnlyStart(startedTalking, at: now) { if !hidesWork, aside?.request != requests { popup.show(.working) }; return }
        if spoken.isEmpty, now - startedTalking < 1, popup.state == .listening || popup.state == .working { return }  // it is not clear yet
        popup.show(.speaking, spoken)
    }

    /// It comes while he is at another one, so from now on Escape would end both.
    func gotNext(_ text: String) {
        guard job.isOpen, session.state.isBusy, Command(text) == nil else { return }
        (joined, waiting) = (true, text)
    }

    func gotJob(_ text: String) {
        log("got a job")
        popup.doing = shown("Got it")  // until he takes the first step
        if now < stopsUntil { stopsUntil = 0; DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in self?.stopEverything() } }
        if noteAtWork { (noteAtWork, report) = (false, "") }
        if hasTurned, !report.isEmpty, !noteAtWork { finished.append(report); report = "" }  // that was the result of the one before
        hasTurned = false
        (jobAt, hidesWork, hasCalledBack) = (now, false, false)
        (before, stepName) = (request, "")
        (lastJob, request, requests, waiting) = (text, text, requests + 1, nil)
        if timerWish?.isIn(text) == true { (timerWish, lastJob) = (nil, "") }
        job.start(at: now)
    }

    /// From the name to the sound. It has heard you, but cannot listen yet.
    func drawLoading() {
        if popup.state != .connecting { (loadingSince, spokeEarly) = (now, false) }
        let seconds = now - loadingSince
        if seconds > 1.6, microphone.isTalking { spokeEarly = true }
        popup.show(.connecting, shown(spokeEarly || flow.isHeld ? settings.sound > 0 ? "Wait for the sound" : "Not yet" : seconds > 5 ? "Still getting ready" : ""))
    }

    /// There, Control-C and the like already mean something, so they stay theirs.
    var isTerminalInFront: Bool {
        let app = NSWorkspace.shared.frontmostApplication?.bundleIdentifier?.lowercased() ?? ""
        return ["com.apple.terminal", "iterm", "warp", "ghostty", "kitty", "alacritty", "wezterm", "vscode", "cursor", "windsurf"].contains { app.contains($0) }
    }

    /// Hovering shows all of it. Its own text is better than ours, once it is there.
    var spoken: String {
        guard settings.hasLiveWords else { return "" }
        guard isCaptioned else { return said }
        return !popup.isExpanded ? captions.text : said.isEmpty ? captions.all : said
    }

    var popupQuestion: String {
        let hint: Phrase = microphone.isShared ? "\(Phrase(key: Self.shared)), so press Yes or No" : isTooLate ? "\(settings.howToCall) to answer" : now < unclearUntil ? settings.isPushToTalk ? "Yes or no? For anything else, press No first" : "Yes or no? For anything else, say its name first" : ""
        return permissions.question.text + (hint.isEmpty ? "" : "\n" + hint.text) + "\n" + permissions.details
    }
}
