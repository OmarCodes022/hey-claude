import Foundation

/// Decides when Claude listens. It knows nothing of sound or terminals, so every situation can be tested.
///
/// There is one rule: it listens for a few seconds after its name, and after it talked. Any other time you say its name, also
/// to interrupt it: a cough or a word to somebody else must not stop it, and on many speakers it would hear itself. It never guesses what was a question, or whether you are still there.
/// Nobody has to hang up. After ten quiet minutes the call ends.
/// Push to talk is the other way: the ears are open for as long as you hold the key, and nothing else opens them.
struct Flow {
    enum Talk { case off, connecting, listening, thinking, speaking }
    enum Action: Equatable { case startCall, hangUp, openEars, closeEars, chime, failed }

    static let usual = 4.0
    static let patience = 12.0  // seconds for a call to start
    /// Before the call ends by itself. A new one takes about 3 seconds, and an open one hardly anything, so it is as
    /// long as it can be on the charger: Claude Code ends a silent call itself after 10 minutes.
    static let idle = 590.0, idleOnBattery = 590.0
    var idle = Flow.idle
    static let longest = 30.0  // of sound without a single pause. Nobody talks like that, so it is noise
    /// Seconds after you let go. The call has to hear that you are done: measured, it answers in about 1 second with this, and in 3 to 6
    /// when it is cut off at the last word.
    static let tail = 0.8
    static let ending = 0.9  // isVoice stays on for 0.7 seconds after the last word
    static let late = 6.0  // seconds after a wish. Measured in 30, the last he says about it begins by then
    static let longestHold = 300.0  // then the key must have got lost

    /// Seconds to start talking. With 0 it stops listening as soon as it stops talking, and you always say the name.
    var wait = usual
    /// Push to talk: it does not listen by itself after an answer.
    var isPush = false

    private(set) var isOpen = false  // the ears, as they should be
    /// How much is left of the time to start talking, from 1 to 0. While somebody talks it is all of it.
    func timeLeft(at now: Double) -> Double {
        guard let closesAt else { return 1 }
        return min(1, max(0, (closesAt - now) / (wait > 0 ? wait : Self.usual)))
    }
    private(set) var isHeld = false  // you hold the key
    private var wasHeld = false  // the last thing you said. Then its answer is the end of it, as in push to talk, until you call again
    private var heldAt = 0.0
    private var leavesAt: Double?  // you let go, and this is the end of the tail
    /// Held, or let go just now. Then no pause and no silence closes the ears.
    var isByHand: Bool { isHeld || leavesAt != nil }
    private var talk = Talk.off
    private var isLeaving = false, hasComeBack = false  // the call was taken back while it began; it was already called again once
    private var closesAt: Double?
    private var openedAt = 0.0
    private var pausedAt = 0.0
    private var quietSince = 0.0
    private var chimeDue = false
    /// What it says now is not wanted: do not let it be heard.
    private var isDismissed = false
    private var quietUntil = 0.0
    private(set) var isHushed = false  // the same, but you can go on talking
    private var hushedAt = 0.0, askedAt = 0.0  // the wish was done; you called, or said the wish
    private var sparesUntil = 0.0, hasSpoken = false  // until then what he says is maybe still about the wish, and closes no ears; you, since askedAt
    private var isCut = false  // you called while it was talking
    static let first = 1.2  // seconds after your name. No answer comes so soon, whatever the microphone has heard of you
    private var namedAt = -Double.infinity
    private(set) var cameFirst = false  // it began to talk just when you were about to. You did not hear that
    var isSilent: Bool { isDismissed || isCut && talk == .speaking }
    var isSilentUntilCalled: Bool { isDismissed && quietUntil == Self.untilCalled }
    private var lastWords: [String] = []

    /// You said its name, or pressed the key.
    mutating func called(at now: Double) -> [Action] {
        (leavesAt, hasComeBack, wasHeld) = (nil, false, false)
        let wasHushed = isHushed
        goOn()
        (askedAt, namedAt, hasSpoken, cameFirst) = (now, [.off, .connecting, .thinking].contains(talk) ? -.infinity : now, false, false)
        if isOpen, talk == .listening { return openAfterName(at: now) }  // it already listens, so no sound
        var actions: [Action] = []
        if talk == .off, !(isOpen && chimeDue) { actions.append(.startCall) }  // it was not asked to start already
        if talk == .off { chimeDue = true }
        if talk == .connecting { chimeDue = true }
        if !chimeDue { actions.append(.chime) }
        (isDismissed, quietUntil, isCut, isHushed) = (false, 0, talk == .speaking && !wasHushed, false)
        return actions + openAfterName(at: now)
    }

    /// The key is held. From now on only letting go of it closes the ears, or something that matters more.
    mutating func hold(at now: Double) { if isOpen { (isHeld, heldAt, leavesAt, closesAt) = (true, now, nil, nil) } }

    /// The call hears the silence after that, and answers. wasHeard: it could hear you at all. Else there is nothing to wait for.
    mutating func letGo(at now: Double, wasHeard: Bool = true) -> [Action] {
        guard isHeld else { return [] }
        (isHeld, leavesAt, wasHeld) = (false, now + Self.tail, true)
        return wasHeard ? [] : leave()
    }

    /// What you interrupted stays silent.
    private mutating func leave() -> [Action] {
        let wasCut = isCut && talk == .speaking, actions = close()
        isCut = wasCut
        return actions
    }

    /// What it says now is a new answer, and not the rest of what you interrupted. On a speaker that plays late, both can look like one.
    mutating func hearsNew() { if !isHeld { isCut = false } }

    /// For seconds: until you call it again, or there is something that you wait for. Measured, some answers to a plain "dismiss" come 5 seconds later.
    static let untilCalled = Double.infinity
    /// Closes its ears, and keeps it silent for what it was about to say. seconds: at least that long, because an answer to
    /// your last words may still come.
    mutating func dismiss(at now: Double, for seconds: Double = 0) -> [Action] {
        if talk == .speaking || talk == .thinking || seconds > 0 {
            (isDismissed, quietUntil, isHushed) = (true, isSilentUntilCalled ? quietUntil : now + seconds, false)
        }
        return close()
    }

    /// Nobody needs its answer to what you have just said, because the app has done it. The ears stay as they are, for as long as after any pause.
    /// since: when you said it.
    mutating func hush(at now: Double, for seconds: Double, since: Double? = nil) {
        guard talk != .off, talk != .connecting, quietUntil < Self.untilCalled else { return }  // it has not heard you, or is silent anyway
        (isDismissed, quietUntil, isHushed) = (true, isDismissed ? max(quietUntil, now + seconds) : now + seconds, true)
        (hushedAt, askedAt, sparesUntil, hasSpoken) = (now, since ?? now, 0, false)
        if isOpen, closesAt == nil, !isByHand { closesAt = now + (wait > 0 ? wait : Self.usual) }  // it was thinking already
    }
    /// You went on with something else, and that needs an answer.
    mutating func unhush() { sparesUntil = 0; if isHushed { speakUp() } }
    /// You call again, or go on talking. From now on you hear all he says, so no answer can get lost. But it may still be about the wish.
    private mutating func goOn() { if isHushed { unhush(); sparesUntil = hushedAt + Self.late } }

    /// The work is done, so what it says next is the result. That is for you, even right after you dismissed it.
    mutating func expectResult() {
        if talk != .speaking { speakUp() } else if isHushed || quietUntil == Self.untilCalled { quietUntil = 0 }  // he still talks of something else, and what comes after that is heard
    }
    /// It asks you for a yes or no, maybe at this very moment.
    mutating func speakUp() { (isDismissed, quietUntil, isHushed) = (false, 0, false) }

    /// Also for a permission question, or another app that needs the microphone.
    mutating func close() -> [Action] {
        (chimeDue, isCut, closesAt, isHeld, leavesAt) = (false, false, nil, false, nil)
        guard isOpen else { return [] }
        if talk == .off || talk == .connecting { isLeaving = true }
        isOpen = false
        return [.closeEars]
    }

    /// Call this often. isVoice: somebody is talking right now, and it is not Claude.
    /// isTalking: the same without any delay, and it can be Claude.
    /// begins: he starts a sentence. On a speaker that plays late, new can miss the breath before it.
    /// hasJob: it still owes you a result, so that its words until then do not open the ears.
    /// isPlaying: music or a video. It would take that for you, answer it, and listen again without end. So then only its name opens them.
    mutating func update(_ new: Talk, isBusy: Bool, isVoice: Bool, hasJob: Bool = false, isPlaying: Bool = false, isTalking: Bool = false, begins: Bool = false, at now: Double) -> [Action] {
        let old = talk
        talk = new
        if isOpen, new == .connecting || new == .off && old == .off, now - openedAt > Self.patience { return close() + [.failed] }
        var actions: [Action] = []
        if isHeld, now - heldAt > Self.longestHold { actions += letGo(at: now) }
        if let leavesAt, now >= leavesAt { actions += leave() }
        if isOpen, isVoice, now - askedAt > Self.ending { hasSpoken = true; goOn() }
        if begins, !isHeld {
            if now < sparesUntil { isCut = false }
            if isDismissed, now >= quietUntil { unhush(); speakUp() }  // on a speaker that plays late he never seems to stop between two sentences
        }
        if hasSpoken, !isTalking, !isVoice, new != .speaking { sparesUntil = 0 }  // you are done, so what he begins now is the answer
        switch new {
        case .off:
            speakUp()
            if old != .off, isOpen, !hasComeBack, old != .connecting || isLeaving {
                (hasComeBack, isLeaving, chimeDue, closesAt, openedAt) = (true, false, true, nil, now)
                return actions + [.startCall]
            }
            return old == .off ? [] : old == .connecting && isOpen ? close() + [.failed] : close()
        case .connecting: break
        case .thinking:
            if isHushed { actions += checkEnd(isVoice: isVoice, isPlaying: isPlaying, at: now) } else if isOpen { stayOpen(at: now) }
            isCut = false  // what you interrupted is over, and what comes now is a new answer. With open ears it would hear itself
        case .speaking:
            if isHeld { isCut = true }  // you are not done yet
            if old == .listening || old == .thinking, isOpen, !isHushed, now >= sparesUntil, now - namedAt < Self.first { (isCut, cameFirst) = (true, true) }  // you have only just called, so it is about something else
            if isCut || isOpen && now < sparesUntil { stayOpen(at: now) } else { actions += isHushed ? checkEnd(isVoice: isVoice, isPlaying: isPlaying, at: now) : close() }
        case .listening:
            isLeaving = false
            if chimeDue {
                chimeDue = false
                actions = [.chime] + openAfterName(at: now)
            }
            if old == .speaking || old == .thinking {
                if isCut, !isOpen {}  // you interrupted it, and let go of the key
                else if !isDismissed, isCut || !hasJob && !isPlaying && !isPush && !wasHeld || isOpen { actions += isCut ? openAfterName(at: now) : open(at: now, for: wait) }
                isCut = false
            }
            if isDismissed, now >= quietUntil { speakUp() }
            actions += checkEnd(isVoice: isVoice, isPlaying: isPlaying, at: now)
        }
        if isOpen || isBusy || new != .listening || old != .listening { quietSince = now }
        if !isPush, now - quietSince > idle { actions.append(.hangUp); quietSince = now }
        return actions
    }

    private mutating func checkEnd(isVoice: Bool, isPlaying: Bool, at now: Double) -> [Action] {
        guard isOpen, let end = closesAt else { return [] }
        if !isVoice, !isPlaying { pausedAt = now }  // a song has pauses too
        if isVoice, now - max(pausedAt, openedAt) < Self.longest { closesAt = max(end, now + (wait > 0 ? wait : Self.usual)) }  // a pause gets all of it
        return now >= closesAt! ? close() : []
    }

    private mutating func stayOpen(at now: Double) { (closesAt, openedAt) = (nil, now) }

    private mutating func openAfterName(at now: Double) -> [Action] { open(at: now, for: wait > 0 ? wait : Self.usual) }

    private mutating func open(at now: Double, for seconds: Double) -> [Action] {
        (closesAt, openedAt) = (isByHand ? nil : now + seconds, now)
        guard !isOpen else { return [] }
        isOpen = true
        return [.openEars]
    }

    // Hearing itself

    mutating func said(_ text: String) { lastWords = Self.words(text) }

    /// Whether what the call took for your words are its own. One word can be yours.
    func isEcho(_ text: String) -> Bool {
        let words = Self.words(text)
        return words.count > 2 && words.count <= lastWords.count
            && (0...lastWords.count - words.count).contains { Array(lastWords[$0..<$0 + words.count]) == words }
    }

    private static func words(_ text: String) -> [String] {
        text.lowercased().split { !$0.isLetter && !$0.isNumber && $0 != "'" }.map(String.init)
    }
}
