import AppKit

/// The settings, and what changes while the app runs.
extension Controller {
    func useSettings() {
        flow.wait = settings.listenSeconds
        useTalkMode()
        Chime.level = settings.sound
        microphone.easily = settings.easily
        (popup.isAtTop, popup.screen) = (settings.isPopupAtTop, settings.popupScreen)
        if let place = settings.signPlace, place != sign.place { sign.place = place }
        if wake != settings.wake {
            if !wake.isEmpty { microphone.use(net: settings.wakeSound, checker: settings.wakeChecker, isLong: settings.isLongName) }
            wake = settings.wake
        }
        if language != settings.language {
            let isStart = language.isEmpty
            language = settings.language
            if !isStart || language != "en" { change(to: language) }
            appWindow.retitle()
            window.retitle()
        } else if hasBegun, settings.hasLiveWords, !hasCaptions, !language.isEmpty { startCaptions() }
        useShortcuts()
    }

    private func useTalkMode() {
        guard flow.isPush != settings.isPushToTalk else { return }
        act(flow.close())
        flow.isPush = settings.isPushToTalk
        microphone.wakes = !flow.isPush
        log(flow.isPush ? "push to talk" : "hands free")
    }

    func useShortcuts() {
        // In push to talk there would be no way to talk without it.
        let problems = keys.use(settings.shortcuts.filter { !(settings.isPushToTalk && $0.key == "talk" && $0.value.lowercased() == "off") })
        popup.hint = shown("\(settings.howToCall) to interrupt")
        stayQuick(settings.isPushToTalk || keys.hasDouble)
        popup.keys = [.dismiss: keys.shortcuts[.dismiss]?.name.text, .stop: keys.shortcuts[.stop]?.name.text, .yes: keys.shortcuts[.yes]?.name.text, .no: keys.shortcuts[.no]?.name.text].compactMapValues { $0 }
        menuBar.shortcut = keys.shortcuts[.talk]?.name.text
        log("shortcuts: " + HotKeys.Key.allCases.map { "\($0.name) \(keys.shortcuts[$0]?.label ?? "off")" }.joined(separator: ", "))
        if !problems.isEmpty { tell(problems.joined(by: ". ")) } else if note?.hasPrefix("The shortcut") == true { note = nil }
    }

    /// The one before it goes on until the new one is there, which can take a minute the first time.
    private func change(to new: String) {
        let words = Words.of(new)
        languageNote = "Getting the language. The one before it works until then"
        Task {
            do {
                try await Dictation(words.locale).load()
                guard language == new else { return }
                (Words.now, hasCaptions, languageNote) = (words, false, nil)
                if hasBegun { startDictations() }
            } catch {
                log("no \(words.locale): \(error)")
                guard language == new else { return }
                settings.set("language", "en")  // or Claude and the app would speak two languages
                (language, languageNote) = ("en", "Could not get it. Check the internet, and choose it again")
                if Words.now.locale != Words.english.locale { change(to: "en") }
                if hasBegun { session.restart() }
            }
        }
    }

    func checkUpdates() { Updates.shared.checkDaily(settings) }

    /// What writes down speech. It knows one language at a time.
    func startDictations() {
        dictationRound += 1
        if settings.hasLiveWords { startCaptions() }
        keep("spoken answers") { [listener] in try await listener.start() }
        keep("own words") { [overheard] in try await overheard.start() }
    }

    /// It runs until macOS ends it. Then it is started again, or a spoken yes would be dead until the app is.
    private func keep(_ name: String, _ start: @escaping () async throws -> Void) {
        let round = dictationRound
        Task { [weak self] in
            for pause in [2, 5, 15, 60, 300] + Array(repeating: 600.0, count: 1_000) {
                do { try await start() } catch { self?.log("\(name) are off: \(error)") }
                try? await Task.sleep(for: .seconds(pause))
                guard let self, round == dictationRound else { return }  // another language has taken over
            }
        }
    }

    private func startCaptions() {
        guard !hasCaptions else { return }
        hasCaptions = true
        keep("captions") { [captions] in try await captions.start() }
    }

    /// Claude takes these only when it starts.
    func accessChanged() {
        restartsForYou = true
        session.restart()
    }

    // Pause

    var pauseSwitch: MenuBar.Switch {
        .init(title: "Pause for an hour", isOn: { [weak self] in self?.pausedUntil != nil }, turn: { [weak self] in self?.pause(until: self?.pausedUntil == nil ? .now + Pause.hour : nil) },
              onTitle: { [weak self] in self?.pausedUntil.map { shown("Paused until \(Pause.text($0))") } })
    }

    /// It is saved, because it must not listen again only because the Mac or the app was restarted.
    func pause(until end: Date?) {
        pausedUntil = end
        settings.pausedUntil = end
        if end == nil, note?.hasPrefix("Paused until") == true { note = nil }
        checkOtherApps()
    }
}
