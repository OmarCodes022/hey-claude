import AppKit

/// What the pop-up shows.
extension Controller {
    func draw(_ state: Session.State) {
        let hasWork = job.isOpen || state.hasAgents
        popup.hasWork = hasWork
        let isVoice = microphone.isTalking && -spokeAt.timeIntervalSinceNow > 0.8
        if isVoice != popup.isVoice, flow.isOpen { log(isVoice ? "you talk" : "pause") }
        popup.isVoice = isVoice
        popup.isHeld = flow.isByHand
        if flow.isByHand { popup.isFollowing = false }
        popup.timeLeft = popup.isVoice ? 1 : flow.timeLeft(at: now)
        if askedAt != nil { popup.show(.asking, popupQuestion) }
        else if stoppingSince != nil { popup.show(.stopping) }
        else if now < stoppedUntil { popup.show(.stopped) }
        else if let note { popup.show(.note, note) }
        else if state.talk == .speaking, !flow.isSilent { drawTalking() }
        else if flow.isOpen, talk == .connecting || talk == .off { drawLoading() }
        else if flow.isOpen, !flow.isHeld, state.talk == .thinking, now - (thinksSince ?? now) > 1 { popup.show(.thinking) }
        else if flow.isOpen {
            if isVoice, microphone.isSaying { (popup.isFollowing, popup.hasSpoken) = (false, true) }  // now you do, so it is like after its name
            popup.show(popup.isFollowing ? .following : .listening, popup.isFollowing ? spoken : "")
        }
        else if let sent, sent.hasVoice || state.talk == .thinking { popup.show(.thinking) }
        else if hasWork, !hidesWork, !state.needsClick { popup.show(.working) }
        else { popup.show(.hidden) }
        thinksSince = state.talk == .thinking ? thinksSince ?? now : nil
        keys.set(.dismiss, on: isYourTurn || state.talk == .speaking && !flow.isSilent)
        let isActive = isYourTurn || state.isWorking || state.talk == .speaking || !permissions.waiting.isEmpty
        keys.set(.stop, on: isActive && !(keys.shortcuts[.stop]?.belongsToTerminals == true && isTerminalInFront))
    }

    /// Its first words do not get a screen when they only start a job: Working stays, or comes in their place.
    func drawTalking() {
        if job.isOnlyStart(startedTalking, at: now) { if !hidesWork { popup.show(.working) }; return }
        if spoken.isEmpty, now - startedTalking < 1, popup.state == .listening || popup.state == .working { return }  // it is not clear yet
        popup.show(.speaking, spoken)
    }

    func gotJob() {
        log("got a job")
        if hasTurned, !report.isEmpty, !noteAtWork, !session.state.hasAgents { finished.append(report); report = "" }  // that was the result of the one before
        hasTurned = false
        (jobAt, hidesWork, hasCalledBack) = (now, false, false)
        job.start(at: now)
    }

    /// From the name to the sound. It has heard you, but cannot listen yet.
    func drawLoading() {
        if popup.state != .connecting { (loadingSince, spokeEarly) = (now, false) }
        let seconds = now - loadingSince
        if seconds > 1.6, microphone.isTalking { spokeEarly = true }
        popup.show(.connecting, spokeEarly || flow.isHeld && settings.sound > 0 ? "Wait for the sound" : seconds > 5 ? "Still getting ready" : "")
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

    var popupQuestion: String { "\(permissions.question)\n\(permissions.details)" }
}
