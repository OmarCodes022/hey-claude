import Foundation

/// Learning the voice of the user: ten times the name, and some seconds of work.
extension Model {
    enum Learning: Equatable { case off, listening, working, done, failed }
    static let names = 10

    func beginLearning() {
        guard learning != .listening, learning != .working else { return }
        (learning, words, learnHint, heardWordAt) = (.listening, [], shown("Say it now"), app.now)
        Task { await app.microphone.start() }  // before the setup is done, nothing else did, or it was still refused then
        let recorder = Recorder(net: Learner.everybody, isLong: learnsLong) { [weak self] answer, word in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.said(answer, word) } }
        }
        app.microphone.onLearn = { recorder.hear($0) }
    }

    /// In a loud room no word stands out, and then nothing would happen without a reason.
    func watchLearning() {
        guard learning == .listening, app.now - heardWordAt > 12 else { return }
        (heardWordAt, learnHint, refusals) = (app.now, shown("I hear no single word. Come closer, or try it where it is quieter"), refusals + 2)
    }

    /// Not every voice and every room works. Then there is another way, so that nobody is stuck in the setup.
    var isHardToLearn: Bool { refusals >= 4 || learning == .failed }
    var canBeCalled: Bool { app.microphone.hasNet || settings.isPushToTalk }
    func holdKeyInstead() {
        endLearning()
        talk("push_to_talk")
        step += 1
    }

    /// Forgets the recordings. They were never written to the disk.
    func endLearning() {
        guard learning != .off else { return }
        app.microphone.onLearn = nil
        (words, refusals) = ([], 0)
        learnRun += 1  // what is still being learned is not wanted any more
        learning = .off
    }

    func said(_ answer: Recorder.Answer, _ word: [Float]) {
        guard learning == .listening else { return }
        if answer != .tooShort { heardWordAt = app.now }
        switch answer {
        case .tooShort: return  // a click, or a key
        case .tooLong: refusals += 1; learnHint = shown("I heard more than \u{201C}\(learnsName)\u{201D}. Say only that, then wait a moment")
        case .other: refusals += 1; learnHint = shown(isHardToLearn ? "Hard to hear today. Come closer, or try it where it is quieter" : learnsLong ? "Both words, please: \u{201C}Hey Claude\u{201D}. Once more" : "That did not sound like \u{201C}Claude\u{201D}. Once more")
        case .good:
            words.append(word)
            let left = Self.names - words.count
            learnHint = shown(left == 1 ? "Good. One more" : words.count == 6 ? "Good. Four more, one from further away" : words.count == 3 ? "Good. Now a bit quieter" : "Good. \(left) more")
            if left == 0 { learn() }
        }
    }

    private func learn() {
        app.microphone.onLearn = { _ in }
        let words = words, isLong = learnsLong
        (learning, learnHint, self.words) = (.working, shown("Learning your voice. It takes about half a minute, so keep this open"), [])
        learnRun += 1
        let run = learnRun
        Task {
            var isKept = false
            if isLong {
                let checker = await Task.detached(priority: .userInitiated) { try? Teacher.teach(words, isLong: true) }.value
                guard run == learnRun else { return }  // you closed it, so nothing changes
                isKept = checker.map(settings.keep(longName:)) ?? false
            } else {
                let net = await Task.detached(priority: .userInitiated) { try? (Learner.learn(words), Teacher.teach(words)) }.value
                guard run == learnRun else { return }
                isKept = net.map { settings.keep(voice: $0.0, checker: $0.1) } ?? false
            }
            app.microphone.onLearn = nil
            guard isKept else {
                app.log("could not learn the voice")
                return (learning, learnHint) = (.failed, shown("That did not work. Try it again"))
            }
            app.log("learned the voice")
            if isLong, !settings.isLongName {  // that is why it was learned
                set("wake", "hey-claude")
                app.restartsSoon = app.hasBegun  // Claude hears of it once it has nothing to do
            }
            app.microphone.use(net: settings.wakeSound, checker: settings.wakeChecker, isLong: settings.isLongName)
            (learning, learnHint) = (.done, shown(isLong ? "Now it only answers to \u{201C}Hey Claude\u{201D}" : "It knows your voice now"))
            objectWillChange.send()
        }
    }

    var learnedOn: Phrase {
        if let date = settings.learnedOn { return "Learned on \(day: date), from \(Self.names) recordings" }
        return app.microphone.hasNet ? "It knows it already" : "Not learned yet. Until then, use the shortcut"
    }
}
