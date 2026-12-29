import AppKit

/// One press, and the newer version is there. Never in the middle of something, and when it does not work, the old one stays.
extension Controller {
    enum Update: Equatable { case no, loading(Double), ready(URL), failed(String) }

    /// shows: also in the pop-up, for who pressed it there.
    func startUpdate(shows: Bool = false) {
        switch update { case .loading, .ready: return; default: break }
        guard Installer.canUpdate, hasBegun else { NSWorkspace.shared.open(Updates.page); return }
        remind(in: Self.offerAgain)  // when it does not work, it is not offered again at once
        update = .loading(0)
        Task {
            guard case .newer(let version) = await Updates.shared.look() else { return failed("GitHub did not answer. Try it again later") }
            if shows { tell("Getting version \(version). It opens again by itself") }
            do {
                let new = try await Installer.get(version) { done in Task { @MainActor [weak self] in if case .loading = self?.update { self?.update = .loading(done) } } }
                update = .ready(new)
            } catch {
                failed(error as? Installer.Problem == .download ? "The download did not work. Check the internet, and try again" : error as? Installer.Problem == .place ? "It could not be put into Applications. The old version stays" : "The download is not right, so nothing was changed. Try it again later")
            }
        }
    }

    private func failed(_ why: String) {
        update = .failed(why)
        tell(why)
    }

    /// Nobody talks or works, nothing waits to be said or answered, and no question is open. The app is gone for some seconds.
    func canLeave(_ state: Session.State) -> Bool {
        isQuiet(state) && isIdle && laterSince == nil && !state.needsClick && !waitsForYou && askedAt == nil && !listener.isSpeaking && !listener.isAsking
            && ![.listening, .working].contains(appWindow.model.learning)
    }

    /// Once that is so.
    func checkUpdate(_ state: Session.State) {
        guard case .ready(let new) = update, canLeave(state) else { return }
        do {
            try Installer.swap(to: new)
            log("puts the new version in its place")
            Installer.openAgain(Installer.app)
            update = .no
        } catch { failed("It could not be put into Applications. The old version stays") }
    }

    /// The first start of a version that is new here. Whatever it needs and nobody was asked for yet comes on one page, once, and can be closed.
    func welcomeVersion(_ mine: String = Updates.version) {
        guard settings.isSetUp, mine != settings.lastVersion, mine.first?.isNumber == true else { return }
        let isNewer = settings.lastVersion.map { mine.compare($0, options: .numeric) == .orderedDescending } ?? true
        guard isNewer else { return settings.set("last_version", mine) }
        Task {
            await MacAccess.look()
            AccessState.shared.refresh()
            let model = appWindow.model, new = model.missingNeeds.filter { !settings.askedNeeds.contains($0.rawValue) }
            // Only when it is closed: macOS may open the app again for a switch, and then what is left comes once more.
            let isSeen = { [weak self] in
                guard let self else { return }
                settings.set("last_version", mine)
                settings.set("asked_needs", Array(Set(settings.askedNeeds + new.map(\.rawValue))).sorted())
            }
            guard new.isEmpty else {
                return appWindow.showNews(new, version: mine) { [weak self] in
                    isSeen()
                    if let self, MacAccess.needsNewStart, canLeave(session.state) { Moving.openAgain() }
                }
            }
            isSeen()
            let end = now + 6
            tell("Updated to version \(mine)", until: { [weak self] in (self?.now ?? .infinity) > end })
        }
    }
}
