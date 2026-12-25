import Foundation

/// Claude changes the settings itself when you ask for it, with this app run as "--settings". It asks here, and only here is it done.
extension Controller {
    func option(_ words: [String], answer: @escaping (String) -> Void) {
        let options = options
        guard let name = words.first else {
            return answer(options.map { "\($0.name) = \($0.now())   (\($0.values)): \($0.about)" }.joined(separator: "\n"))
        }
        guard let option = options.first(where: { $0.name == name }) else { return answer("There is no setting \(name). There are: \(options.map(\.name).joined(separator: ", "))") }
        let value = words.dropFirst().joined(separator: " "), old = option.now()
        guard !value.isEmpty else { return answer("\(name) = \(old)") }
        if let step = option.warning?(value), old != value {
            if isLocked, !settings.whileLocked { return answer("Not changed: the Mac is locked, and this needs a spoken yes. Tell the user to unlock it first, and to ask again.") }
            log("may Claude set \(name) to \(value)?")
            permissions.ask(step) { [weak self] yes in
                guard yes else { return answer("The user said no. \(name) stays \(old).") }
                if name == "permissions", value == "never" { self?.settings.agreedAt = .now }
                self?.change(option, to: value, from: old, answer)
            }
            return
        }
        change(option, to: value, from: old, answer)
    }

    private func change(_ option: Option, to value: String, from old: String, _ answer: (String) -> Void) {
        if let problem = option.change(value) { return answer("Not changed. It has to be \(problem).") }
        guard settings.isSaved else { return answer("It counts now, but it could not be saved, so it is gone after a restart. The settings folder may be locked.") }
        log("Claude set \(option.name): \(old) -> \(value)")
        useSettings()
        appWindow.model.objectWillChange.send()
        if option.restarts { restartsSoon = true }
        answer("Done." + (old.isEmpty ? "" : " \(option.name) was \(old), and is now \(option.now()).") + (option.restarts || option.name == "pause" ? " It counts once this talk is over." : ""))
    }

    func checkTidy(_ state: Session.State) {
        let isQuiet = !flow.isOpen && !job.isOpen && untold.isEmpty && relayed == nil && laterRelays.isEmpty && permissions.waiting.isEmpty && !restartsSoon && !noteAtWork
        if session.tidyUp(isQuiet: isQuiet) { log("sums up the long conversation") }
    }

    /// Claude itself asked for it, so not before it has told you.
    func checkSoon(_ state: Session.State) {
        guard restartsSoon || pausesSoon != nil, !state.isWorking, state.talk == .off, !flow.isOpen, untold.isEmpty, permissions.waiting.isEmpty else { return }
        if restartsSoon {
            log("starts Claude again with the new settings")
            if startsFresh { session.startFresh() } else { accessChanged() }
            (restartsSoon, startsFresh) = (false, false)
        }
        if let pausesSoon { pause(until: pausesSoon.end) }
        pausesSoon = nil
    }
}
