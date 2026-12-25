import AppKit

/// The settings, and what changes while the app runs.
extension Controller {
    func useSettings() {
        flow.wait = settings.listenSeconds
        useTalkMode()
        Chime.level = settings.sound
        microphone.easily = settings.easily
        (popup.isAtTop, popup.screen, popup.call) = (settings.isPopupAtTop, settings.popupScreen, settings.call)
        if wake != settings.wake {
            if !wake.isEmpty { microphone.use(net: settings.wakeSound, checker: settings.wakeChecker, isLong: settings.isLongName) }
            wake = settings.wake
        }
        if language != settings.language {
            let isStart = language.isEmpty
            language = settings.language
            if !isStart || language != "en" { change(to: language) }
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
        popup.hint = settings.howToCall + " to interrupt"
        stayQuick(settings.isPushToTalk || keys.hasDouble)
        popup.keys = [.dismiss: keys.shortcuts[.dismiss]?.label, .stop: keys.shortcuts[.stop]?.label].compactMapValues { $0 }
        menuBar.shortcut = keys.shortcuts[.talk]?.label
        log("shortcuts: " + HotKeys.Key.allCases.map { "\($0.name) \(keys.shortcuts[$0]?.label ?? "off")" }.joined(separator: ", "))
        if !problems.isEmpty { tell(problems.joined(separator: ". ")) } else if note?.hasPrefix("The shortcut") == true { note = nil }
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
                settings.set("language", nil)  // or Claude and the app would speak two languages
                (language, languageNote) = ("en", "Could not get it. Check the internet, and choose it again")
                if Words.now.locale != Words.english.locale { change(to: "en") }
                if hasBegun { session.restart() }
            }
        }
    }

    func checkUpdates() { Updates.shared.checkDaily(settings) { [weak self] in self?.tell($0) } }

    /// What writes down speech. It knows one language at a time.
    func startDictations() {
        if settings.hasLiveWords { startCaptions() }
        Task { do { try await listener.start() } catch { log("spoken answers are off: \(error)") } }
        Task { do { try await overheard.start() } catch { log("own words are off: \(error)") } }
    }

    private func startCaptions() {
        guard !hasCaptions else { return }
        hasCaptions = true
        Task { do { try await captions.start() } catch { log("captions are off: \(error)") } }
    }

    /// Claude takes these only when it starts.
    func accessChanged() {
        session.restart()
        if settings.hasFullAccess { window.show() }
    }

    // Pause

    var pauseSwitch: MenuBar.Switch {
        .init(title: "Pause for an hour", isOn: { [weak self] in self?.pausedUntil != nil }, turn: { [weak self] in self?.pause(until: self?.pausedUntil == nil ? .now + Pause.hour : nil) },
              onTitle: { [weak self] in self?.pausedUntil.map { "Paused until \(Pause.text($0))" } })
    }

    /// It is saved, because it must not listen again only because the Mac or the app was restarted.
    func pause(until end: Date?) {
        pausedUntil = end
        settings.pausedUntil = end
        if end == nil, note?.hasPrefix("Paused until") == true { note = nil }
        checkOtherApps()
    }
}
